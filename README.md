# Computer Graphics - Lab 4

實作 3D 軟體著色管線，完成全部基礎任務（透視校正重心座標、Phong Shading、Flat Shading、Gouraud Shading）與加分題 **貼圖著色器（Texture Shader）**，同時追蹤並修正範本框架多項渲染與解析問題。

## 任務總覽

| 項目 | 實作位置 | 核心方法 | 狀態 |
| :--- | :--- | :--- | :---: |
| 前置移植 | `HW4/Matrix4.pde`、`util.pde`、`GameObject.pde`、`Camera.pde`、`HW4.pde` | 移植 HW1–HW3 函式；對齊 HW4 `+Z` 朝前相機座標與 Inspector 同步軌道相機 | 完成 |
| 1. 重心座標（透視校正） | `HW4/util.pde`、`GameObject.pde` | 2D Edge Function 螢幕重心權重 + `1/w` 透視校正歸一化 + Early-Z 優化 | 完成 |
| 2. Phong Shading | `HW4/Material.pde`、`ColorShader.pde` | 共用 Phong 光照模型、$`(M^{-1})^T`$ 法線矩陣、逐像素插值法線與高光 | 完成 |
| 3. Flat Shading | `HW4/Material.pde`、`ColorShader.pde` | 世界空間面法線 $`(w_1 - w_0) \times (w_2 - w_0)`$ 與質心單次光照計算 | 完成 |
| 4. Gouraud Shading | `HW4/Material.pde`、`ColorShader.pde` | 逐頂點計算光照顏色，光柵化階段插值顏色輸出 | 完成 |
| 5. 加分題：Texture Shader | `HW4/Material.pde`、`ColorShader.pde`、`util.pde`、`Mesh.pde`、`Renderer.pde` | JDK `ImageIO`（支援 `.png`/`.jpg`/`.bmp`）、同名自動配對、雙線性取樣與 `FlipV` 切換 | 完成 |

---

## 1. 重心座標與透視校正插值（`util.pde`、`GameObject.pde`）

- **為何需要透視校正**：透視投影後的螢幕（NDC）座標與 3D 空間屬性呈非線性關係，直接用螢幕空間重心權重 $`(\alpha_s, \beta_s, \gamma_s)`$ 插值會導致斜視平面產生對角線折彎（仿射扭曲）。改以齊次座標 `w`（正比於視角深度）加權並歸一化：

```math
w_i = \frac{\lambda_{s,i} / W_i}{\sum_{j=0}^{2} \lambda_{s,j} / W_j}, \quad i \in \{0, 1, 2\}
```

- **光柵化效能與 Early-Z 發現**：
  - 透視除法後的 $`z_{\text{NDC}}`$ 與 $`1/z_{\text{view}}`$ 成線性關係，在**螢幕空間才是線性**的；因此 `GameObject.Draw()` 先以螢幕空間權重 $`(\alpha_s, \beta_s, \gamma_s)`$ 計算 `z` 並進行 **Early-Z 深度測試**，被遮擋像素直接跳過透視校正、`varying` 插值與 `fragmentShader()` 呼叫。
  - 每物件僅計算一次 `M`、`MVP`、`normalMat`，並於內層迴圈重用暫存緩衝區（零額外配置），搭配近平面與 NDC 視錐包圍盒剔除。

```java
// util.pde：透視校正重心座標（含 w <= 0 與退化三角形防護）
float[] barycentric(Vector3 P, Vector4[] verts) {
    Vector4 AW = verts[0], BW = verts[1], CW = verts[2];
    if (AW.w <= 1e-6f || BW.w <= 1e-6f || CW.w <= 1e-6f) {
        return new float[] { 0.0f, 0.0f, 0.0f };
    }

    Vector3 A = AW.homogenized(), B = BW.homogenized(), C = CW.homogenized();
    float area = edgeFunction(A.x, A.y, B.x, B.y, C.x, C.y);
    if (abs(area) < 1e-6f) return new float[] { 0.0f, 0.0f, 0.0f };

    float invArea = 1.0f / area;
    float alphaS = edgeFunction(B.x, B.y, C.x, C.y, P.x, P.y) * invArea;
    float betaS  = edgeFunction(C.x, C.y, A.x, A.y, P.x, P.y) * invArea;
    float gammaS = 1.0f - alphaS - betaS;

    float wa = alphaS / AW.w, wb = betaS / BW.w, wc = gammaS / CW.w;
    float sum = wa + wb + wc;
    if (abs(sum) < 1e-6f) return new float[] { 0.0f, 0.0f, 0.0f };

    float invSum = 1.0f / sum;
    return new float[] { wa * invSum, wb * invSum, wc * invSum };
}
```

> 以大幅傾斜的 `quad.obj` 搭配 `checker.png` 驗證：棋盤格直線在強烈透視縮放下仍筆直無對角折彎。

![Barycentric Perspective-Correct Interpolation](assets/barycentric.png)

---

## 2. 馮氏著色（Phong Shading：`Material.pde`、`ColorShader.pde`）

- **共用 Phong 光照方程**：將 Ambient / Diffuse / Specular 抽成 `computePhongLighting()` 供四種著色器共用：

```math
I = I_a \odot K_a \odot \text{albedo} + I_L \cdot \text{intensity} \cdot \left( K_d \max(N \cdot L, 0)\,\text{albedo} + K_s \max(R \cdot V, 0)^m \right)
```

- 其中 $`R = 2(N \cdot L)N - L`$；當 $`N \cdot L \le 0`$（背光面）時不計算高光，避免偶數次方 `m = 20` 產生假亮點，輸出前將 RGB 限制於 `[0, 1]`。
- **法線矩陣修正**：原範本在 `PhongVertexShader` 直接以 `M.mult(normal)` 變換法線，非均勻縮放時法線會偏斜；改用逆轉置矩陣 $`(M^{-1})^T`$（`normalMat.MulDirection(n)`），並在 Fragment 端對插值後的法線重新單位化。

```java
// ColorShader.pde：共用 Phong 光照計算
Vector4 computePhongLighting(Vector3 wPos, Vector3 wNormal, Vector3 albedo,
                             Vector3 Ka, float Kd, float Ks, float shininess) {
    Light light = basic_light;
    Vector3 N = wNormal.unit_vector();
    Vector3 L = light.transform.position.sub(wPos).unit_vector();
    Vector3 V = main_camera.transform.position.sub(wPos).unit_vector();

    Vector3 ambient = AMBIENT_LIGHT.product(Ka).product(albedo);
    float ndotl = Vector3.dot(N, L);
    float diffuseFactor = 0.0f, specFactor = 0.0f;
    if (ndotl > 0.0f) {
        diffuseFactor = Kd * ndotl;
        Vector3 R = N.mult(2.0f * ndotl).sub(L);
        specFactor = Ks * pow(max(0.0f, Vector3.dot(R, V)), shininess);
    }

    Vector3 lightRGB = light.light_color.mult(light.intensity);
    Vector3 out = ambient.add(lightRGB.product(albedo).mult(diffuseFactor))
                         .add(lightRGB.mult(specFactor));
    return new Vector4(constrain(out.x, 0.0f, 1.0f),
                       constrain(out.y, 0.0f, 1.0f),
                       constrain(out.z, 0.0f, 1.0f), 1.0f);
}
```

![Phong Shading](assets/phong.png)

---

## 3. 平面著色（Flat Shading：`Material.pde`、`ColorShader.pde`）

- **框架追蹤與傳參設計**：
  - 追蹤 `GameObject.Draw()` 可發現：Vertex Shader 回傳的 `result[0]` 必為三個頂點的 `gl_Position`，其餘 `result[1..k]` 皆會經 `barycentric` 插值後作為 `varying[0..k-1]` 傳入 `Material.fragmentShader(fragPos, varying)`，而 `FragmentShader` 的 `varying[0]` 固定為螢幕座標。
  - 原 `FlatMaterial` 僅傳入 `MVP`，未傳入 `M`、`albedo`、`Ka` 與 `(Kd, Ks, m)`；將材質基底參數統一提升至 `Material` 基底類後，在 `FlatMaterial` 補齊 uniform 並把插值後的 `varying[0]` 轉交 `FlatFragmentShader`。
- **實作方法**：於 `FlatVertexShader` 中以世界座標三頂點外積求幾何面法線 $`N_f = \text{normalize}((w_1 - w_0) \times (w_2 - w_0))`$，並以三角形質心 $`C = (w_0 + w_1 + w_2) / 3`$ 計算單一顏色（相較單一頂點在近距點光源下更穩定），傳給三個頂點相同顏色；Fragment 端直接輸出，每片三角形僅計算一次光照。

```java
// ColorShader.pde：FlatVertexShader（每三角形僅計算一次光照）
Vector3 faceNormal = Vector3.cross(wPos[1].sub(wPos[0]), wPos[2].sub(wPos[0])).unit_vector();
Vector3 centroid = wPos[0].add(wPos[1]).add(wPos[2]).dive(3.0f);
Vector4 faceColor = computePhongLighting(centroid, faceNormal, albedo, Ka, kdksm.x, kdksm.y, kdksm.z);

Vector4[] v_color = { faceColor, faceColor, faceColor };
return new Vector4[][] { gl_Position, v_color };
```

![Flat Shading](assets/flat.png)

---

## 4. 高洛德著色（Gouraud Shading：`Material.pde`、`ColorShader.pde`）

- **實作方法**：`GouraudMaterial` 傳入頂點位置與平滑頂點法線（`triangle.normal`）以及 `MVP`、`M`、`normalMat` 與材質係數；`GouraudVertexShader` 對三個頂點各自計算完整 Phong 光照顏色，透過光柵化器以重心座標內插顏色，`GouraudFragmentShader` 直接輸出內插後的顏色（clamp 至 `[0, 1]`）。

```java
// ColorShader.pde：GouraudVertexShader（逐頂點光照，光柵化端插值顏色）
for (int i = 0; i < 3; i++) {
    Vector4 pos4 = aVertexPosition[i].getVector4(1.0f);
    gl_Position[i] = MVP.mult(pos4);
    Vector3 wPos = M.mult(pos4).xyz();
    Vector3 wNormal = normalMat.MulDirection(aVertexNormal[i]).unit_vector();
    v_color[i] = computePhongLighting(wPos, wNormal, albedo, Ka, kdksm.x, kdksm.y, kdksm.z);
}
return new Vector4[][] { gl_Position, v_color };
```

![Gouraud Shading](assets/gouraud.png)

---

### 三種著色方法差異比較（Flat vs. Gouraud vs. Phong）

| 比較項目 | Flat Shading | Gouraud Shading | Phong Shading |
| :--- | :--- | :--- | :--- |
| **光照計算頻率** | 每三角形 1 次（Vertex Shader） | 每頂點 1 次（Vertex Shader） | 每像素 1 次（Fragment Shader） |
| **插值對象** | 無變化（整面固定單色） | 頂點顏色 RGB | 世界座標與法向量（逐像素再單位化） |
| **視覺效果** | 明顯多邊形稜角與分面感 | 表面平滑，但面中央高光容易模糊、弱化或呈星狀／多邊形痕跡 | 曲率過渡最細膩，鏡面高光圓潤銳利、位置精準 |
| **運算成本** | 最低 | 中等 | 最高（隨覆蓋像素數線性增加） |

> 同模型（`Knot.obj`）、同視角與相同材質色（`RGB = (0.336, 0.809, 1.000)`）下之三種著色對比：

| Flat Shading | Gouraud Shading | Phong Shading |
| :---: | :---: | :---: |
| ![Flat](assets/flat.png) | ![Gouraud](assets/gouraud.png) | ![Phong](assets/phong.png) |

---

## 5. 加分題：貼圖著色器（Texture Shader）

繼承 `Material` 實作 `TextureMaterial`（於 `MaterialEnum` 新增 `TM`）以及 `TextureVertexShader` / `TextureFragmentShader`，將透視校正插值後的 UV 座標取樣結果作為表面 `albedo` 結合 Phong 光照：

- **標準 JDK `ImageIO` 載入與快取（`util.pde`）**：Processing 內建 `loadImage()` 不支援 `.bmp`（如 50MB 的 `Elon_Musk_head.bmp`），改以標準 JDK `javax.imageio.ImageIO` 統一載入 `.png`/`.jpg`/`.jpeg`/`.bmp` 並快取於 `HashMap<String, PImage>`，無須任何外部函式庫。
- **同名自動配對與自訂選圖（`Material.pde`、`Renderer.pde`）**：切換至 `TextureMaterial` 時自動搜尋 `data/Textures/<模型名>.{png,jpg,jpeg,bmp}`（無對應貼圖則退回 `checker.png`），並在 Inspector 提供 `Texture` 選圖按鈕與 `FlipV: ON/OFF` 切換。
- **UV 軸向與雙線性取樣（`util.pde`）**：
  - 實測發現 `cat.obj`、`quad.obj` 採標準 OBJ 左下原點 UV（需 `tv = 1 - v`），而 `Elon_Musk_head.obj` 採 DirectX 左上原點 UV（`tv = v`）；載入 `Elon_Musk_head.bmp` 時自動切為 `FlipV: OFF`，亦可手動切換。
  - 使用 `u - floor(u)` 進行支援負 UV 的重複包覆（Repeat Wrap），並以位元運算 `((c >> 16) & 0xFF)` 直接讀取 `PImage.pixels[]` 完成 4 鄰點雙線性濾波（Bilinear Filtering）。

```java
// util.pde：支援重複包覆與 V 軸翻轉的快速雙線性貼圖取樣
Vector3 sampleTextureBilinear(PImage tex, float u, float v, boolean flipV) {
    u = u - floor(u);
    v = v - floor(v);
    if (u >= 1.0f) u = 0.0f;
    if (v >= 1.0f) v = 0.0f;
    float tv = flipV ? (1.0f - v) : v;

    int w = tex.width, h = tex.height;
    float fx = u * (w - 1), fy = tv * (h - 1);
    int x0 = (int) fx, y0 = (int) fy;
    int x1 = min(x0 + 1, w - 1), y1 = min(y0 + 1, h - 1);
    float tx = fx - x0, ty = fy - y0;

    int[] px = tex.pixels;
    int c00 = px[y0 * w + x0], c10 = px[y0 * w + x1];
    int c01 = px[y1 * w + x0], c11 = px[y1 * w + x1];
    float w00 = (1 - tx) * (1 - ty), w10 = tx * (1 - ty);
    float w01 = (1 - tx) * ty,       w11 = tx * ty;
    float inv255 = 1.0f / 255.0f;

    float r = (w00 * ((c00 >> 16) & 0xFF) + w10 * ((c10 >> 16) & 0xFF)
             + w01 * ((c01 >> 16) & 0xFF) + w11 * ((c11 >> 16) & 0xFF)) * inv255;
    float g = (w00 * ((c00 >> 8)  & 0xFF) + w10 * ((c10 >> 8)  & 0xFF)
             + w01 * ((c01 >> 8)  & 0xFF) + w11 * ((c11 >> 8)  & 0xFF)) * inv255;
    float b = (w00 * (c00 & 0xFF)         + w10 * (c10 & 0xFF)
             + w01 * (c01 & 0xFF)         + w11 * (c11 & 0xFF)) * inv255;
    return new Vector3(r, g, b);
}
```

| `cat.obj` + `cat.jpg`（`FlipV: ON`） | `Elon_Musk_head.obj` + `Elon_Musk_head.bmp`（`FlipV: OFF`） |
| :---: | :---: |
| ![Texture Cat](assets/texture_cat.png) | ![Texture Elon Musk](assets/texture_elon.png) |

---

## 框架追蹤發現與範本修正

在追蹤範本專案架構以實作 Flat / Gouraud / Texture Shader 的過程中，共發現並修正以下問題：

1. **HW4 相機座標系與 HW3 差異（`Camera.pde`）**：HW4 內建 `Camera` 預設位於 `(0, 0, -50)` 且 `setPositionOrientation()` 使用 `RotX * RotY * Trans(-pos)`，使前方物體位於 $`+Z_{\text{view}} > 0`$；同時 `GameObject.Draw()` 與 `debugDraw()` 均已翻轉 Y 軸。因此 `Camera.setSize()` 調整為 `+Z` 朝前映射至 $`z_{\text{NDC}} \in [0, 1]`$，並同步對齊 `setPositionOrientation(pos, lookat)` 與軌道相機。
2. **`.obj` 解析器法線與雙斜線錯誤（`Mesh.pde`）**：原程式碼以行號 `i`（而非字元索引 `j`）判斷 `//`，且將頂點索引 `a, b, c` 直接拿去查詢 `normals.get(...)` 而非使用面資料中的 `vn` 索引，導致 `cat.obj`、`suzanne.obj`、`barbara.obj` 法線錯亂或越界。重寫解析器後完整支援 `v`、`v/vt`、`v//vn`、`v/vt/vn`、負索引與多邊形扇形剖分。
3. **Inspector 狀態與介面修正（`Renderer.pde`、`engine.pde`、`GameObject.pde`）**：
   - 原 `object_color_slider` 誤初始化為 `basic_light.light_color`、切換物件時 `materialButton.name` 未同步、切換材質時重置 `albedo`；皆已修正。
   - `Renderer.run()` 補上 `renderBuffer.updatePixels()`；取消選檔時避免建立空物件；`Vector3.unit_vector()` 與 `Matrix4.Inverse()` 補齊除零防護。
4. **單面模型繞序考量（`GameObject.pde`）**：實測 `quad.obj` 面對預設相機為正向繞序，而封閉模型（`cube`、`suzanne`、`cat` 等）正面為反向繞序，故保留雙面光柵化並以 Early-Z 維持高效能，確保所有內建 `.obj` 模型皆可正常檢視。

---

## AI 工具協助說明

在本次作業中，我使用 AI（Gemini）協助以下事項：
1. 盤點 Lab 4 規格並對照 `CG-Lab-1`～`CG-Lab-3` 分支完成前置移植，排查出 HW4 與 HW3 相機投影座標系差異。
2. 搜尋與驗證重心座標透視校正、Phong / Flat / Gouraud 著色與雙線性貼圖取樣之一手參考資料。
3. 追蹤並修復 `Mesh.pde` `.obj` 法線索引錯誤與 `Renderer.pde` Inspector 滑桿／材質切換 bug，並協助實作簡潔高效的著色器、Early-Z 光柵化與支援 `.bmp` 的 `TextureMaterial`。
4. 進行 Processing 4 編譯檢查、數值驗證，以及協助建立 `CG-Lab-4` 分支與排版整理本份 `README.md`。

---

## 參考網站

- **重心座標與透視校正插值**：[Scratchapixel — Perspective Correct Interpolation and Vertex Attributes](https://www.scratchapixel.com/lessons/3d-basic-rendering/rasterization-practical-implementation/perspective-correct-interpolation-vertex-attributes.html)、[Scratchapixel — Barycentric Coordinates](https://www.scratchapixel.com/lessons/3d-basic-rendering/ray-tracing-rendering-a-triangle/barycentric-coordinates.html)、[Andrew K. Chan — Perspective-Correct Interpolation](https://andrewkchan.dev/posts/perspective-interpolation.html)、[Fabian Giesen — A trip through the Graphics Pipeline (Part 6)](https://fgiesen.wordpress.com/2011/07/06/a-trip-through-the-graphics-pipeline-2011-part-6/)、[CSDN — 透視校正插值](https://blog.csdn.net/n5/article/details/100148540)
- **Phong 光照與法線變換**：[LearnOpenGL — Basic Lighting](https://learnopengl.com/Lighting/Basic-Lighting)、[LearnOpenGL — Advanced Lighting](https://learnopengl.com/Advanced-Lighting/Advanced-Lighting)、[Song Ho Ahn — OpenGL Normal Vector Transformation](https://www.songho.ca/opengl/gl_normaltransform.html)、[Wikipedia — Phong reflection model](https://en.wikipedia.org/wiki/Phong_reflection_model)
- **Flat / Gouraud / Phong 著色比較**：[Gabriel Gambetta — Computer Graphics from Scratch: Shading](https://www.gabrielgambetta.com/computer-graphics-from-scratch/13-shading.html)、[Wikipedia — Gouraud shading](https://en.wikipedia.org/wiki/Gouraud_shading)、[OpenGL Wiki — Type Qualifier (GLSL)](https://wikis.khronos.org/opengl/Type_Qualifier_(GLSL))
- **貼圖著色與雙線性濾波**：[LearnOpenGL — Textures](https://learnopengl.com/Getting-started/Textures)、[Gabriel Gambetta — Computer Graphics from Scratch: Textures](https://www.gabrielgambetta.com/computer-graphics-from-scratch/14-textures.html)、[Scratchapixel — Bilinear Filtering](https://www.scratchapixel.com/lessons/mathematics-physics-for-computer-graphics/interpolation/bilinear-filtering.html)、[OpenGL Wiki — Texture](https://wikis.khronos.org/opengl/Texture)
