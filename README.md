# Computer Graphics - Lab 3

實作 3D 軟體渲染引擎，完成全部基礎任務（MVP 矩陣、深度緩衝區、相機控制、背面剔除）、加分題 **4D Clip Space 3D 裁剪**，以及額外的 **Z-Buffer 深度測試線框**。

## 任務總覽

| 項目 | 實作位置 | 核心方法 | 狀態 |
| :--- | :--- | :--- | :---: |
| 前置移植 | `HW3/util.pde`、`Matrix4.pde` | 移植 HW1/HW2 函式；移除 `findBoundBox` 的 `floor/ceil`（修正 NDC 掃描退化） | 完成 |
| 1. 旋轉與 MVP 矩陣 | `Matrix4.pde`、`GameObject.pde`、`Camera.pde` | 右手系旋轉、$T R_y R_x R_z S$、OpenGL LookAt（$-Z$ 朝前）、$z_{\text{NDC}} \in [0, 1]$ 投影 | 完成 |
| 2. 深度緩衝區 | `HW3/util.pde` | 2D 重心座標帶號面積比線性插值 $z_{\text{NDC}}$ | 完成 |
| 3. 相機控制 | `HW3/HW3.pde` | Blender 風格軌道相機（Orbit / Pan / Zoom / Reset） | 完成 |
| 4. 背面剔除 | `HW3/GameObject.pde`、`Renderer.pde` | Clip Space 行列式 $\det([x, y, w])$ 預剔除 + 深度測試線框 | 完成 |
| 5. 加分題：3D 裁剪 | `HW3/GameObject.pde` | 4D Clip Space 6 平面 Sutherland-Hodgman（填色）與 Liang-Barsky（線框） | 完成 |

---

## 1. 旋轉矩陣與 MVP 三大矩陣

- **Y 軸朝上座標系**：繞 Y = **Yaw**、繞 X = **Pitch**、繞 Z = **Roll**。
- **OpenGL 右手系（$-Z$ 朝前）**：與範例操作方向及 `.obj` 模型 CCW 外法線一致。

```java
// Matrix4.pde：Row-Major 右手系旋轉矩陣
void makeRotX(float a) { // Pitch（俯仰）
    makeIdentity();
    m[5] = cos(a);  m[6]  = -sin(a);
    m[9] = sin(a);  m[10] =  cos(a);
}

void makeRotY(float a) { // Yaw（偏航）
    makeIdentity();
    m[0] =  cos(a); m[2]  = sin(a);
    m[8] = -sin(a); m[10] = cos(a);
}

// GameObject.pde：對應 worldToLocal() 取反矩陣，順序為先縮放 → 旋轉 (Z→X→Y) → 平移
Matrix4 localToWorld() {
    return Matrix4.Trans(transform.position)
        .mult(Matrix4.RotY(transform.rotation.y))
        .mult(Matrix4.RotX(transform.rotation.x))
        .mult(Matrix4.RotZ(transform.rotation.z))
        .mult(Matrix4.Scale(transform.scale));
}
```

```java
// Camera.pde：View Matrix（OpenGL 右手系，-Z 朝前）
void setPositionOrientation(Vector3 pos, Vector3 lookat) {
    Vector3 top = Vector3.UnitY();
    Vector3 zAxis = pos.sub(lookat);                   // 相機背後方向 (+Z_view)
    zAxis = zAxis.near_zero() ? Vector3.UnitZ().mult(-1) : zAxis.unit_vector();

    Vector3 right = Vector3.cross(top, zAxis);         // 視線平行 top 時改用備用軸防呆
    if (right.near_zero()) right = Vector3.cross(Vector3.UnitZ(), zAxis);
    right = right.unit_vector();

    Vector3 up = Vector3.cross(zAxis, right).unit_vector();
    Matrix4 rotT = new Matrix4(right, up, zAxis);      // 正交旋轉矩陣轉置 R^T
    rotT.m[15] = 1.0f;                                 // 該建構子預設 m[15]=0，務必補 1
    worldView = rotT.mult(Matrix4.Trans(pos.mult(-1))); // V = R^T * T(-pos)
}

// Camera.pde：Projection Matrix（映射至 x,y ∈ [-1,1]、z ∈ [0,1]）
void setSize(int w, int h, float n, float f) {
    wid = w; hei = h; near = n; far = f;
    projection = Matrix4.Zero();                       // 確保 m[15] = 0（不可用 Identity）
    float aspect = (float) wid / (float) hei;
    float scale = 1.0f / tan(radians(GH_FOV) * 0.5f);

    projection.m[0]  = scale / aspect;
    projection.m[5]  = -scale;                         // 負號修正 Processing 螢幕 Y 軸朝下
    projection.m[10] = -far / (far - near);            // z_view = -n → 0, z_view = -f → 1
    projection.m[11] = -(far * near) / (far - near);
    projection.m[14] = -1.0f;                          // w_clip = -z_view > 0
}
```

![MVP Transform](assets/mvp_transform.png)

---

## 2. 深度緩衝區（`util.pde`）

- 經透視除法後的 $z_{\text{NDC}}$ 與 $1/z_{\text{view}}$ 成線性關係，可直接用 2D 重心座標精確插值。
- **發現**：預設 `GH_NEAR_MAX = 0.1`、`GH_FAR = 1000` 時，距離 10 處因 $1/z$ 非線性壓縮已達 $z_{\text{NDC}} \approx 0.99$（近純白）；拉近物體或調大近平面即可清楚呈現灰階深度漸層。

```java
// 2D 外積（回傳兩倍帶號面積）
float edgeFunction(float ax, float ay, float bx, float by, float cx, float cy) {
    return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);
}

// 重心座標插值求三角形平面上 (x, y) 的深度 z
public float getDepth(float x, float y, Vector3[] vertex) {
    Vector3 A = vertex[0], B = vertex[1], C = vertex[2];
    float area = edgeFunction(A.x, A.y, B.x, B.y, C.x, C.y);
    if (abs(area) < 1e-6f) return 1.0f; // 退化三角形回傳遠平面，避免除零與誤覆蓋前景

    // 以對邊小三角形面積比求重心權重 (alpha, beta, gamma)
    float alpha = edgeFunction(B.x, B.y, C.x, C.y, x, y) / area;
    float beta  = edgeFunction(C.x, C.y, A.x, A.y, x, y) / area;
    float gamma = 1.0f - alpha - beta;
    return alpha * A.z + beta * B.z + gamma * C.z;
}
```

![Depth Buffer](assets/depth_buffer.png)

---

## 3. 相機控制（`HW3.pde`）

參考 **Blender** 軌道相機操作（僅在左側畫布內觸發，不干擾右側面板）：
- **Orbit**：左／中鍵拖曳 ｜ **Pan**：右鍵或 `Shift + 中鍵` 拖曳 ｜ **Zoom**：滾輪 ｜ **Reset**：`R` 鍵

```java
float camYaw = 0, camPitch = 0, camDist = 10;

void mouseDragged(MouseEvent e) {
    if (!engine.renderer.checkInBox(new Vector3(mouseX, mouseY, 0))) return;
    float dx = mouseX - pmouseX, dy = mouseY - pmouseY;
    if (mouseButton == RIGHT || (mouseButton == CENTER && e.isShiftDown())) {
        // Pan：直接從 worldView 第 0、1 列取相機 right / up 軸，速度隨距離縮放
        float[] m = main_camera.worldView.m;
        float s = camDist * 0.002f;
        lookat.minus(new Vector3(m[0], m[1], m[2]).mult(dx * s));
        lookat.plus(new Vector3(m[4], m[5], m[6]).mult(dy * s));
    } else {
        // Orbit：繞 lookat 旋轉，限制 pitch ±89° 避免萬向鎖翻轉
        camYaw += dx * 0.01f;
        camPitch = constrain(camPitch + dy * 0.01f, radians(-89), radians(89));
    }
}

void mouseWheel(MouseEvent e) {
    if (engine.renderer.checkInBox(new Vector3(mouseX, mouseY, 0)))
        camDist = constrain(camDist * (1 + e.getCount() * 0.1f), 1, 200); // 等比例縮放
}

void cameraControl() {
    if (keyPressed && (key == 'r' || key == 'R')) { lookat.setZero(); camYaw = camPitch = 0; camDist = 10; }
    // 複用自製旋轉矩陣計算軌道偏移，更新相機位置
    Vector3 offset = Matrix4.RotY(-camYaw).mult(Matrix4.RotX(camPitch)).MulDirection(new Vector3(0, 0, -camDist));
    cam_position = lookat.add(offset);
    main_camera.setPositionOrientation(cam_position, lookat);
}
```

![Camera Control](assets/camera_control.png)

---

## 4. 背面剔除與深度測試線框（`GameObject.pde`、`Renderer.pde`）

- **Clip Space 背面剔除**：在裁剪前直接以行列式判定背面，不受 $w \le 0$ 影響，且可先跳過一半三角形。
- **發現與進階優化**：載入 `mona.obj` 等多層模型時，背面剔除只會移除背向面，無法移除「被前方正面擋住的後方正面」。將 `Renderer.run()` 的 `debugDraw()` 移至 `Draw()` 後、`image(renderBuffer)` 前，並讓線框逐像素比對 `GH_DEPTH` 即可達成乾淨不透底的立體線框。

```java
// Clip Space 3×3 行列式 det([x, y, w])：與 NDC 2D 繞序同號且不除以 w，安全免疫 w <= 0
boolean isBackface(Vector4 a, Vector4 b, Vector4 c) {
    return a.x * (b.y * c.w - c.y * b.w)
         - b.x * (a.y * c.w - c.y * a.w)
         + c.x * (a.y * b.w - b.y * a.w) >= 0;
}

// 帶深度測試的線框繪製（直接寫入 renderBuffer，隱藏被前方正面遮擋的線段）
void drawDepthLine(Vector3 a, Vector3 b, int W, int H) {
    float x0 = map(a.x, -1, 1, 0, W), y0 = map(a.y, -1, 1, 0, H);
    float x1 = map(b.x, -1, 1, 0, W), y1 = map(b.y, -1, 1, 0, H);
    int steps = max(1, int(max(abs(x1 - x0), abs(y1 - y0))));
    for (int s = 0; s <= steps; s++) {
        float t = (float) s / steps;
        int x = round(lerp(x0, x1, t)), y = round(lerp(y0, y1, t));
        if (x < 0 || x >= W || y < 0 || y >= H) continue;
        float z = lerp(a.z, b.z, t);
        float bias = max(1e-5f, (1.0f - z) * 0.005f); // 配合非線性深度的微小偏移，防止 Z-fighting
        int idx = y * W + x;
        if (z <= GH_DEPTH[idx] + bias) renderBuffer.pixels[idx] = color(0);
    }
}
```

![Backculling](assets/backculling.png)

#### `drawDepthLine()` 深度測試線框前後對比（`mona.obj`）

| 僅背面剔除（無 `drawDepthLine`） | 背面剔除 + `drawDepthLine()` 深度測試 |
| :---: | :---: |
| ![Before Depth Wireframe](assets/depth_wireframe_before.jpg) | ![After Depth Wireframe](assets/depth_wireframe_after.png) |

---

## 5. 加分題：3D 齊次空間裁剪（`GameObject.pde`）

在 `homogenized()` 之前的 **4D Clip Space** 對 6 個平面裁剪，避免 $w \le 0$ 除零與爆線：
- **`Draw()` 填色**：4D Sutherland-Hodgman（`clipPolygon`）→ Triangle Fan 拆解 → Early-Z 光柵化。
- **`debugDraw()` 線框**：4D Liang-Barsky（`clipLine`）只裁原始三邊，不產生畫布邊緣封口線。

```java
// 6 個視錐裁剪平面係數 (nx, ny, nz, nw)，內部條件為 dot(v, p) >= 0
final float[][] CLIP_PLANES = {
    { 0, 0,  1, 0 }, { 0, 0, -1, 1 }, // Near (z >= 0，最先裁以保證 w >= near > 0), Far (z <= w)
    { 1, 0,  0, 1 }, {-1, 0,  0, 1 }, // Left (x >= -w), Right (x <= w)
    { 0, 1,  0, 1 }, { 0,-1,  0, 1 }  // Top  (y >= -w), Bottom (y <= w)
};

float clipDist(Vector4 v, float[] p) {
    return v.x * p[0] + v.y * p[1] + v.z * p[2] + v.w * p[3];
}

Vector4 lerp4(Vector4 a, Vector4 b, float t) { // x, y, z, w 四分量同步線性插值
    return new Vector4(lerp(a.x, b.x, t), lerp(a.y, b.y, t), lerp(a.z, b.z, t), lerp(a.w, b.w, t));
}

// 4D Sutherland-Hodgman（多邊形裁剪，供 Draw Triangle Fan 光柵化使用）
ArrayList<Vector4> clipPolygon(Vector4[] verts) {
    ArrayList<Vector4> poly = new ArrayList<Vector4>(java.util.Arrays.asList(verts));
    for (float[] p : CLIP_PLANES) {
        if (poly.isEmpty()) break;
        ArrayList<Vector4> next = new ArrayList<Vector4>();
        Vector4 prev = poly.get(poly.size() - 1);
        float prevD = clipDist(prev, p);
        for (Vector4 curr : poly) {
            float currD = clipDist(curr, p);
            if ((currD >= 0) != (prevD >= 0)) next.add(lerp4(prev, curr, prevD / (prevD - currD))); // 跨面求交點
            if (currD >= 0) next.add(curr);                                                         // 內部點保留
            prev = curr; prevD = currD;
        }
        poly = next;
    }
    return poly;
}

// 4D Liang-Barsky（線段參數裁剪，供 debugDraw 避免邊框多出封口線）
Vector4[] clipLine(Vector4 a, Vector4 b) {
    float t0 = 0, t1 = 1;
    for (float[] p : CLIP_PLANES) {
        float dA = clipDist(a, p), dB = clipDist(b, p), d = dB - dA;
        if (abs(d) < 1e-6f) { if (dA < 0) return null; } // 平行且在平面外
        else if (d > 0)     { t0 = max(t0, -dA / d); }   // 由外進內，縮緊起點
        else                { t1 = min(t1, -dA / d); }   // 由內出外，縮緊終點
        if (t0 > t1) return null;                        // 區間為空，整條線段在視錐外
    }
    return new Vector4[]{ lerp4(a, b, t0), lerp4(a, b, t1) };
}
```

| 畫布邊界 3D 裁剪 | 近平面穿模 3D 裁剪（無爆線） |
| :---: | :---: |
| ![3D Clipping Boundary](assets/clipping_boundary.png) | ![3D Clipping Near](assets/clipping_near.png) |

---

## AI 工具協助說明

在本次作業中，我使用 AI（Gemini）協助以下事項：
1. 盤點 Lab 3 規則與範本架構，排查 HW1/HW2 移植遺漏與 `findBoundBox` NDC 精度問題。
2. 對照範例 GIF 驗證 OpenGL 右手系與 Processing Y 軸朝下的矩陣符號，並排查 `Camera::setSize` `m[15]` 未清零錯誤。
3. 討論重心座標插值深度、Blender 軌道相機（利用 `MouseEvent.isShiftDown()` 精簡實作）與背面剔除原理。
4. 協助設計並實作精簡版 4D Clip Space 裁剪（Sutherland-Hodgman + Liang-Barsky + 齊次行列式背面剔除）與深度測試線框。
5. 協助建立 `CG-Lab-3` 分支與排版整理本份 `README.md`。

---

## 參考網站

- **變換與座標系**：[LearnOpenGL — Coordinate Systems](https://learnopengl.com/Getting-started/Coordinate-Systems)、[Song Ho Ahn — OpenGL Transformation](https://www.songho.ca/opengl/gl_transform.html)
- **相機與投影矩陣**：[LearnOpenGL — Camera](https://learnopengl.com/Getting-started/Camera)、[Song Ho Ahn — OpenGL Projection Matrix](https://www.songho.ca/opengl/gl_projectionmatrix.html)、[Scratchapixel — Perspective Projection Matrix](https://www.scratchapixel.com/lessons/3d-basic-rendering/perspective-and-orthographic-projection-matrix/what-are-projection-matrices-and-where-why-are-they-used.html)
- **深度緩衝與背面剔除**：[Gabriel Gambetta — Hidden Surface Removal](https://gabrielgambetta.com/computer-graphics-from-scratch/hidden-surface-removal.html)、[LearnOpenGL — Depth Testing](https://learnopengl.com/Advanced-OpenGL/Depth-testing)、[LearnOpenGL — Face Culling](https://learnopengl.com/Advanced-OpenGL/Face-culling)
- **3D 齊次空間裁剪**：[Blinn & Newell (1978) — Clipping Using Homogeneous Coordinates](https://www.semanticscholar.org/paper/Clipping-using-homogeneous-coordinates-Blinn-Newell/497a973878c87e357ff4741b394eb106eb510177)、[Gabriel Gambetta — Clipping](https://gabrielgambetta.com/computer-graphics-from-scratch/clipping.html)
