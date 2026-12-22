public class GameObject {
    Transform transform;
    Mesh mesh;
    String name;
    Material material;
    MaterialEnum me;

    GameObject() {
        transform = new Transform();
    }

    GameObject(String fname) {
        transform = new Transform();
        setMesh(fname);
        String fileName = new File(fname).getName();
        int dot = fileName.lastIndexOf('.');
        name = (dot > 0) ? fileName.substring(0, dot) : fileName;
        material = new PhongMaterial();
        me = MaterialEnum.PM;
    }

    void reset() {
        transform.position.setZero();
        transform.rotation.setZero();
        transform.scale.setOnes();
    }

    void setMesh(String fname) {
        mesh = new Mesh(fname);
    }

    void Draw() {
        if (mesh == null) return;

        // Compute object matrices once per Draw instead of once per triangle.
        Matrix4 M = localToWorld();
        Matrix4 MVP = main_camera.Matrix().mult(M);
        Matrix4 normalMat = M.Inverse().transposed();

        int w = renderBuffer.width;
        int h = renderBuffer.height;
        float halfW = w * 0.5f;
        float halfH = h * 0.5f;
        float ndcStepX = 2.0f / w;
        float ndcStepY = 2.0f / h;
        float near = main_camera.near;

        // Reusable scratch buffers keep the inner rasterization loop allocation-free.
        Vector3[] sPos = { new Vector3(), new Vector3(), new Vector3() };
        Vector3 fragPos = new Vector3();
        Vector4[] varying = null;

        for (int i = 0; i < mesh.triangles.size(); i++) {
            Triangle triangle = mesh.triangles.get(i);
            Vector4[][] result = material.vertexShader(triangle, M, MVP, normalMat);
            Vector4[] glPos = result[0];

            // Skip triangles touching or behind the near plane to avoid perspective blow-up.
            if (glPos[0].w <= near || glPos[1].w <= near || glPos[2].w <= near) continue;

            float invW0 = 1.0f / glPos[0].w;
            float invW1 = 1.0f / glPos[1].w;
            float invW2 = 1.0f / glPos[2].w;
            sPos[0].set(glPos[0].x * invW0, glPos[0].y * invW0, glPos[0].z * invW0);
            sPos[1].set(glPos[1].x * invW1, glPos[1].y * invW1, glPos[1].z * invW1);
            sPos[2].set(glPos[2].x * invW2, glPos[2].y * invW2, glPos[2].z * invW2);
            Vector3 s0 = sPos[0], s1 = sPos[1], s2 = sPos[2];

            // Backface culling is intentionally disabled: quad.obj is single-sided facing +Z
            // while the default camera sits at z = -50 looking toward +Z.
            float area = edgeFunction(s0.x, s0.y, s1.x, s1.y, s2.x, s2.y);
            if (abs(area) < 1e-6f) continue;

            // Frustum bounding-box rejection in NDC [-1, 1] x [-1, 1] x [0, 1].
            float bbMinX = min(s0.x, min(s1.x, s2.x));
            float bbMaxX = max(s0.x, max(s1.x, s2.x));
            float bbMinY = min(s0.y, min(s1.y, s2.y));
            float bbMaxY = max(s0.y, max(s1.y, s2.y));
            if (bbMaxX < -1.0f || bbMinX > 1.0f || bbMaxY < -1.0f || bbMinY > 1.0f) continue;
            if (max(s0.z, max(s1.z, s2.z)) < 0.0f || min(s0.z, min(s1.z, s2.z)) > 1.0f) continue;

            int minX = max(0, floor((bbMinX + 1.0f) * halfW));
            int maxX = min(w - 1, ceil((bbMaxX + 1.0f) * halfW));
            int minY = max(0, floor((bbMinY + 1.0f) * halfH));
            int maxY = min(h - 1, ceil((bbMaxY + 1.0f) * halfH));

            int varyingCount = result.length - 1;
            if (varying == null || varying.length != varyingCount) {
                varying = new Vector4[varyingCount];
                for (int m = 0; m < varyingCount; m++) varying[m] = new Vector4();
            }

            float invArea = 1.0f / area;
            for (int y = minY; y <= maxY; y++) {
                float ry = (y + 0.5f) * ndcStepY - 1.0f;
                int rowOffset = (h - 1 - y) * w;
                for (int x = minX; x <= maxX; x++) {
                    float rx = (x + 0.5f) * ndcStepX - 1.0f;

                    // Screen-space barycentric test handles both CW and CCW windings after dividing by area.
                    float alphaS = edgeFunction(s1.x, s1.y, s2.x, s2.y, rx, ry) * invArea;
                    float betaS  = edgeFunction(s2.x, s2.y, s0.x, s0.y, rx, ry) * invArea;
                    float gammaS = 1.0f - alphaS - betaS;
                    if (alphaS < -1e-5f || betaS < -1e-5f || gammaS < -1e-5f) continue;

                    // Early-Z: linear screen-space NDC z is exact (since 1/z_view is linear in screen space).
                    float z = alphaS * s0.z + betaS * s1.z + gammaS * s2.z;
                    int index = rowOffset + x;
                    if (z < 0.0f || z >= GH_DEPTH[index]) continue;

                    // Perspective-correct interpolation weights (identical to util.pde::barycentric).
                    float pa = alphaS * invW0;
                    float pb = betaS  * invW1;
                    float pc = gammaS * invW2;
                    float pSum = pa + pb + pc;
                    if (abs(pSum) < 1e-6f) continue;
                    float invSum = 1.0f / pSum;
                    pa *= invSum;
                    pb *= invSum;
                    pc *= invSum;

                    for (int m = 0; m < varyingCount; m++) {
                        Vector4[] attr = result[m + 1];
                        Vector4 v0 = attr[0], v1 = attr[1], v2 = attr[2];
                        varying[m].x = v0.x * pa + v1.x * pb + v2.x * pc;
                        varying[m].y = v0.y * pa + v1.y * pb + v2.y * pc;
                        varying[m].z = v0.z * pa + v1.z * pb + v2.z * pc;
                        varying[m].w = v0.w * pa + v1.w * pb + v2.w * pc;
                    }

                    fragPos.set(rx, ry, z);
                    Vector4 c = material.fragmentShader(fragPos, varying);

                    GH_DEPTH[index] = z;
                    int r = (int) (constrain(c.x, 0.0f, 1.0f) * 255.0f + 0.5f);
                    int g = (int) (constrain(c.y, 0.0f, 1.0f) * 255.0f + 0.5f);
                    int b = (int) (constrain(c.z, 0.0f, 1.0f) * 255.0f + 0.5f);
                    renderBuffer.pixels[index] = 0xFF000000 | (r << 16) | (g << 8) | b;
                }
            }
        }
        update();
    }

    void update() {
    }

    void debugDraw() {
        Matrix4 MVP = main_camera.Matrix().mult(localToWorld());
        if (mesh == null)
            return;
        float near = main_camera.near;
        for (int i = 0; i < mesh.triangles.size(); i++) {
            Triangle triangle = mesh.triangles.get(i);
            Vector4[] clip = new Vector4[3];
            boolean behind = false;
            for (int j = 0; j < 3; j++) {
                clip[j] = MVP.mult(triangle.verts[j].getVector4(1.0f));
                if (clip[j].w <= near) {
                    behind = true;
                    break;
                }
            }
            if (behind) continue;

            Vector3[] img_pos = new Vector3[3];
            for (int j = 0; j < 3; j++) {
                Vector3 ndc = clip[j].homogenized();
                img_pos[j] = new Vector3(
                        map(ndc.x, -1, 1, renderer_size.x, renderer_size.z),
                        map(ndc.y, 1, -1, renderer_size.y, renderer_size.w),
                        ndc.z);
            }

            CGLine(img_pos[0].x, img_pos[0].y, img_pos[1].x, img_pos[1].y);
            CGLine(img_pos[1].x, img_pos[1].y, img_pos[2].x, img_pos[2].y);
            CGLine(img_pos[2].x, img_pos[2].y, img_pos[0].x, img_pos[0].y);
        }
    }

    String getGameObjectName() {
        return name;
    }

    Matrix4 localToWorld() {
        return Matrix4.Trans(transform.position).mult(Matrix4.RotY(transform.rotation.y))
                .mult(Matrix4.RotX(transform.rotation.x)).mult(Matrix4.RotZ(transform.rotation.z))
                .mult(Matrix4.Scale(transform.scale));
    }

    Matrix4 worldToLocal() {
        return Matrix4.Scale(transform.scale.inv()).mult(Matrix4.RotZ(-transform.rotation.z))
                .mult(Matrix4.RotX(-transform.rotation.x)).mult(Matrix4.RotY(-transform.rotation.y))
                .mult(Matrix4.Trans(transform.position.mult(-1)));
    }

    Vector3 forward() {
        return (Matrix4.RotZ(transform.rotation.z).mult(Matrix4.RotX(transform.rotation.y))
                .mult(Matrix4.RotY(transform.rotation.x)).zAxis()).mult(-1);
    }
}
