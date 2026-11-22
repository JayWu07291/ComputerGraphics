# Computer Graphics - Lab 2

本次作業實作了一個基礎 2D 光柵化引擎，包含所有基礎任務與加分題 **2×2 SSAA 超級採樣抗鋸齒**。

## 任務總覽

| 項目 | 實作位置 | 採用方法 | 狀態 |
| --- | --- | --- | :---: |
| 前置作業 | `HW2/util.pde` (`CGLine`) | 移植 HW1 Bresenham 直線演算法 | 完成 |
| 1. 2D 變換矩陣 | `HW2/Matrix4.pde` (`makeTrans` / `makeRotZ` / `makeScale`) | Row-Major 4×4 齊次變換矩陣（$T \cdot R_z \cdot S$） | 完成 |
| 2. 包圍盒 | `HW2/util.pde` (`findBoundBox`) | 軸對齊最小外接矩形（AABB）+ 空陣列防呆 | 完成 |
| 3. 點在多邊形內測試 | `HW2/util.pde` (`pnpoly`) | Ray Casting 射線法（Jordan Curve Theorem） | 完成 |
| 4. 多邊形裁切 | `HW2/util.pde` (`Sutherland_Hodgman_algorithm`) | Sutherland-Hodgman 逐邊裁切（NDC 空間） | 完成 |
| 5. 加分題：2×2 SSAA | `HW2/ShapeRenderer.pde`、`Shape.pde`、`HW2.pde` | 兩階段 Per-Sample Color/Depth Buffer + `S` 鍵切換 | 完成 |

---

## 各任務實作說明與成果

### 1. 2D 變換矩陣（`Matrix4.pde`）

讓多邊形能透過右側 Inspector 即時進行平移、旋轉與縮放。

- **矩陣約定**：`Matrix4` 採 Row-Major 儲存、列向量右乘（$v' = Mv$），由 `localToWorld()` 依序組合 $T \cdot R_z \cdot S$。
- **實作重點**：三個函式皆先呼叫 `makeIdentity()`，再填入對應元素：
  - `makeTrans(t)`：平移量寫入第 4 欄（`m[3], m[7], m[11]`）。
  - `makeScale(s)`：縮放量寫入主對角線（`m[0], m[5], m[10]`）。
  - `makeRotZ(a)`：滑桿數值即為弧度（$0 \sim 6.28$），直接代入：
    $$
    R_z(a) = \begin{bmatrix} \cos a & -\sin a & 0 & 0 \\ \sin a & \cos a & 0 & 0 \\ 0 & 0 & 1 & 0 \\ 0 & 0 & 0 & 1 \end{bmatrix}
    $$

![Transform](assets/transform.png)

---

### 2. 包圍盒與點在多邊形內測試（`findBoundBox`、`pnpoly`）

先用包圍盒縮小掃描範圍，再逐像素判斷是否落在多邊形內並填色。

- **`findBoundBox`（AABB 包圍盒）**：
  - 走訪所有畫布座標頂點求 `minX, minY, maxX, maxY`，取 `floor()` / `ceil()` 避免邊緣漏畫，大幅減少 `pnpoly` 呼叫次數。
  - 若多邊形被完全裁切（`v.length == 0`），回傳 `{(0, 0, 0), (-1, -1, 0)}` 讓外層掃描迴圈安全跳過。
- **`pnpoly`（Ray Casting 射線法）**：
  - 從待測點 $(x, y)$ 向 $+x$ 發射水平射線，交點數為奇數代表在內部、偶數代表在外部，可正確填滿 `Star` 等**凹多邊形**。
  - 半開區間條件 `(vertexes[i].y > y) != (vertexes[j].y > y)` 可同時避免「射線打到頂點重複計數」與「水平邊除以零」。

```java
boolean pnpoly(float x, float y, Vector3[] vertexes) {
    if (vertexes == null || vertexes.length < 3) return false;
    boolean result = false;
    for (int i = 0, j = vertexes.length - 1; i < vertexes.length; j = i++) {
        boolean intersect = ((vertexes[i].y > y) != (vertexes[j].y > y)) &&
            (x < (vertexes[j].x - vertexes[i].x) * (y - vertexes[i].y) / (vertexes[j].y - vertexes[i].y) + vertexes[i].x);
        if (intersect) result = !result;
    }
    return result;
}
```

![PNPOLY and Bounding Box](assets/pnpoly_boundbox.png)

---

### 3. Sutherland-Hodgman 多邊形裁切（`util.pde`）

在 NDC 座標空間（$[-1, 1]$）逐一對畫布四條邊進行裁切，確保超出畫布的幾何不會被繪製出去。

- **演算法流程**：依序取出 `engine.boundary` 的每條邊 $(A \to B)$，走訪多邊形每條邊 $(P \to Q)$ 並依進出狀態決定輸出頂點：
  - 內 → 內：輸出 $Q$
  - 外 → 內：輸出交點 $I$、$Q$
  - 內 → 外：輸出交點 $I$
  - 外 → 外：不輸出
- **開發過程中的關鍵修正**：
  - **繞序方向**：本專案 `engine.boundary` 順序為 `(-1,-1) -> (-1,1) -> (1,1) -> (1,-1)`，內側條件為 2D 外積 $(B - A) \times (C - A) \le 0$（與部分範例的 `>` 相反，方向反了會讓畫布內圖形全部消失）。
  - **平行防呆**：兩點式行列式交點公式分母接近 `0` 時回傳 `p` 而非 `null`，避免後續存取發生 `NullPointerException`。

```java
boolean isInside(Vector3 a, Vector3 b, Vector3 c) {
    return (b.x - a.x) * (c.y - a.y) <= (b.y - a.y) * (c.x - a.x);
}

Vector3 intersection(Vector3 a, Vector3 b, Vector3 p, Vector3 q) {
    float dcx = a.x - b.x, dcy = a.y - b.y;
    float dpx = p.x - q.x, dpy = p.y - q.y;
    float denominator = dcx * dpy - dcy * dpx;
    if (abs(denominator) < 1e-6) return p;

    float n1 = a.x * b.y - a.y * b.x;
    float n2 = p.x * q.y - p.y * q.x;
    return new Vector3((n1 * dpx - n2 * dcx) / denominator,
                       (n1 * dpy - n2 * dcy) / denominator, 0);
}
```

![Sutherland-Hodgman Clipping](assets/clipping.png)

---

### 4. 加分題：2×2 SSAA 超級採樣抗鋸齒（`ShapeRenderer.pde`、`Shape.pde`、`HW2.pde`）

對畫布內每個像素進行 2×2 子採樣以消除斜邊鋸齒，並為每個子採樣點維護獨立深度，避免重疊處出現異常黑邊。按鍵盤 **`S`** 可即時切換開關對比前後差異。

- **兩階段管線設計**：
  1. **Sample Buffer 光柵化**：在 `ShapeRenderer` 建立畫布區域（`501 × 501`）的 `sampleColor` 與 `sampleDepth` 陣列（每像素 4 格）；每個 `Shape` 對偏移量 $(+0.25, +0.25)$、$(+0.75, +0.25)$、$(+0.25, +0.75)$、$(+0.75, +0.75)$ 各自做 `pnpoly` 與深度測試（`transform.position.z <= sampleDepth[idx]`），通過才寫入。
  2. **統一 Resolve**：所有形狀繪製完畢後，再將每像素 4 個子採樣點的 R、G、B 平均寫回 `pixels[]`（同時註解掉原本 `CGLine` 黑框線，避免蓋住平滑邊緣）。
- **為什麼不會出現異常黑邊**：
  每個子採樣點各自記錄最終可見形狀的顏色與深度，等全部形狀畫完才平均；因此藍色矩形與橘色星星重疊時，交界像素是兩形狀顏色的正確混合，不會錯誤混入背景色或產生黑邊。

#### 抗鋸齒前後對比（按 `S` 切換）

| SSAA OFF（1×1 單點採樣） | SSAA ON（2×2 超級採樣） |
| :---: | :---: |
| ![SSAA OFF](assets/ssaa_compare-1.png) | ![SSAA ON](assets/ssaa_compare-2.png) |

> 開啟 SSAA 後，星星與傾斜矩形的鋸齒明顯平滑化，且藍矩與橘星交界處過渡自然、無異常黑邊。

#### Per-Sample 深度測試（調整 `position z`）

![SSAA Overlap and Depth](assets/ssaa_overlap.png)

> 將星星的 `position z` 調至 `-1.000`（比矩形更近）後，橘色星星正確覆蓋於藍色矩形前方，交界處依然保持抗鋸齒且無黑邊。

---

## AI 工具協助說明

在本次作業中，我使用 AI（Gemini）協助以下事項：
1. 整理 Lab 2 作業規則與範本程式碼架構。
2. 提供 `findBoundBox`、`pnpoly`、`Sutherland_Hodgman_algorithm` 的實作方向與偽代碼，並對照 Rosetta Code 範例釐清 `engine.boundary` 繞序差異。
3. 協助排查裁切時圖形消失與交點偏移的錯誤（修正 `isInside` 方向與 `intersection` 公式變數）。
4. 協助設計並實作加分題 2×2 SSAA 的兩階段 Sample Buffer 管線與 `S` 鍵切換功能。
5. 協助建立 `CG-Lab-2` 分支與排版整理本份 `README.md`。

---

## 參考網站

- **變換矩陣**：[Transformation matrix - Wikipedia](https://en.wikipedia.org/wiki/Transformation_matrix)、[Transformations - LearnOpenGL](https://learnopengl.com/Getting-started/Transformations)
- **包圍盒**：[Rasterization: a Practical Implementation - Scratchapixel](https://www.scratchapixel.com/lessons/3d-basic-rendering/rasterization-practical-implementation/rasterization-stage.html)
- **點在多邊形內**：[Jordan curve theorem - Wikipedia](https://en.wikipedia.org/wiki/Jordan_curve_theorem)、[PNPOLY - W. Randolph Franklin](https://wrfranklin.org/Research/Short_Notes/pnpoly.html)
- **多邊形裁切**：[Sutherland–Hodgman algorithm - Wikipedia](https://en.wikipedia.org/wiki/Sutherland%E2%80%93Hodgman_algorithm)、[Sutherland-Hodgman polygon clipping - Rosetta Code](https://rosettacode.org/wiki/Sutherland-Hodgman_polygon_clipping)
- **SSAA 抗鋸齒**：[SSAA 原理與黑邊問題分析 - 知乎](https://zhuanlan.zhihu.com/p/484890144)、[Anti-Aliasing - Computer Graphics Compendium](https://graphicscompendium.com/theory/15-anti-aliasing)
