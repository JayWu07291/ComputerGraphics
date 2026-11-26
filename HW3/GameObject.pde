public class GameObject {
    Transform transform;
    Mesh mesh;
    String name;
    Shader shader;

    GameObject() {
        transform = new Transform();
    }

    GameObject(String fname) {
        transform = new Transform();
        setMesh(fname);
        String[] sn = fname.split("\\\\");
        name = sn[sn.length - 1].substring(0, sn[sn.length - 1].length() - 4);
        shader = new Shader(new DepthVertexShader(), new DepthFragmentShader());
    }

    void reset() {
        transform.position.setZero();
        transform.rotation.setZero();
        transform.scale.setOnes();
    }

    void setMesh(String fname) {
        mesh = new Mesh(fname);
    }

    final float[][] CLIP_PLANES = {
        { 0, 0,  1, 0 }, { 0, 0, -1, 1 }, // Near (clip first to ensure w > 0), Far
        { 1, 0,  0, 1 }, {-1, 0,  0, 1 }, // Left, Right
        { 0, 1,  0, 1 }, { 0,-1,  0, 1 }  // Top, Bottom
    };

    float clipDist(Vector4 v, float[] p) {
        return v.x * p[0] + v.y * p[1] + v.z * p[2] + v.w * p[3];
    }

    Vector4 lerp4(Vector4 a, Vector4 b, float t) {
        return new Vector4(lerp(a.x, b.x, t), lerp(a.y, b.y, t), lerp(a.z, b.z, t), lerp(a.w, b.w, t));
    }

    boolean isBackface(Vector4 a, Vector4 b, Vector4 c) {
        return a.x * (b.y * c.w - c.y * b.w)
             - b.x * (a.y * c.w - c.y * a.w)
             + c.x * (a.y * b.w - b.y * a.w) >= 0;
    }

    ArrayList<Vector4> clipPolygon(Vector4[] verts) {
        ArrayList<Vector4> poly = new ArrayList<Vector4>(java.util.Arrays.asList(verts));
        for (float[] p : CLIP_PLANES) {
            if (poly.isEmpty()) break;
            ArrayList<Vector4> next = new ArrayList<Vector4>();
            Vector4 prev = poly.get(poly.size() - 1);
            float prevD = clipDist(prev, p);
            for (Vector4 curr : poly) {
                float currD = clipDist(curr, p);
                if ((currD >= 0) != (prevD >= 0)) next.add(lerp4(prev, curr, prevD / (prevD - currD)));
                if (currD >= 0) next.add(curr);
                prev = curr;
                prevD = currD;
            }
            poly = next;
        }
        return poly;
    }

    Vector4[] clipLine(Vector4 a, Vector4 b) {
        float t0 = 0, t1 = 1;
        for (float[] p : CLIP_PLANES) {
            float dA = clipDist(a, p), dB = clipDist(b, p), d = dB - dA;
            if (abs(d) < 1e-6f) { if (dA < 0) return null; }
            else if (d > 0)     { t0 = max(t0, -dA / d); }
            else                { t1 = min(t1, -dA / d); }
            if (t0 > t1) return null;
        }
        return new Vector4[]{ lerp4(a, b, t0), lerp4(a, b, t1) };
    }

    void Draw() {
        Matrix4 MVP = main_camera.Matrix().mult(localToWorld());
        float W = renderer_size.z - renderer_size.x, H = renderer_size.w - renderer_size.y;

        for (Triangle tri : mesh.triangles) {
            Vector4[] cv = shader.vertex.main(new Object[]{tri.verts}, new Object[]{MVP});
            if (isBackface(cv[0], cv[1], cv[2])) continue;

            ArrayList<Vector4> clipped = clipPolygon(cv);
            if (clipped.size() < 3) continue;

            Vector3[] ndc = new Vector3[clipped.size()];
            for (int j = 0; j < ndc.length; j++) ndc[j] = clipped.get(j).homogenized();

            for (int k = 1; k < ndc.length - 1; k++) {
                Vector3[] s = { ndc[0], ndc[k], ndc[k + 1] };
                Vector3[] bb = findBoundBox(s);
                int minX = int(map(constrain(bb[0].x, -1, 1), -1, 1, 0, W));
                int maxX = min(int(ceil(map(constrain(bb[1].x, -1, 1), -1, 1, 0, W))), int(W));
                int minY = int(map(constrain(bb[0].y, -1, 1), -1, 1, 0, H));
                int maxY = min(int(ceil(map(constrain(bb[1].y, -1, 1), -1, 1, 0, H))), int(H));

                for (int y = minY; y < maxY; y++) {
                    for (int x = minX; x < maxX; x++) {
                        float rx = map(x, 0, W, -1, 1), ry = map(y, 0, H, -1, 1);
                        if (!pnpoly(rx, ry, s)) continue;
                        int idx = y * int(W) + x;
                        float z = getDepth(rx, ry, s);
                        if (GH_DEPTH[idx] > z) {
                            Vector4 c = shader.fragment.main(new Object[]{new Vector3(rx, ry, z)});
                            GH_DEPTH[idx] = z;
                            renderBuffer.pixels[idx] = color(c.x * 255, c.y * 255, c.z * 255);
                        }
                    }
                }
            }
        }
        update();
    }

    void update() {
    }

    void drawDepthLine(Vector3 a, Vector3 b, int W, int H) {
        float x0 = map(a.x, -1, 1, 0, W), y0 = map(a.y, -1, 1, 0, H);
        float x1 = map(b.x, -1, 1, 0, W), y1 = map(b.y, -1, 1, 0, H);
        int steps = max(1, int(max(abs(x1 - x0), abs(y1 - y0))));
        for (int s = 0; s <= steps; s++) {
            float t = (float) s / steps;
            int x = round(lerp(x0, x1, t)), y = round(lerp(y0, y1, t));
            if (x < 0 || x >= W || y < 0 || y >= H) continue;
            float z = lerp(a.z, b.z, t);
            float bias = max(1e-5f, (1.0f - z) * 0.005f);
            int idx = y * W + x;
            if (z <= GH_DEPTH[idx] + bias) renderBuffer.pixels[idx] = color(0);
        }
    }

    void debugDraw() {
        Matrix4 MVP = main_camera.Matrix().mult(localToWorld());
        int W = int(renderer_size.z - renderer_size.x), H = int(renderer_size.w - renderer_size.y);
        for (Triangle tri : mesh.triangles) {
            Vector4[] cv = {
                MVP.mult(tri.verts[0].getVector4(1.0)),
                MVP.mult(tri.verts[1].getVector4(1.0)),
                MVP.mult(tri.verts[2].getVector4(1.0))
            };
            if (isBackface(cv[0], cv[1], cv[2])) continue;

            for (int e = 0; e < 3; e++) {
                Vector4[] seg = clipLine(cv[e], cv[(e + 1) % 3]);
                if (seg == null) continue;
                drawDepthLine(seg[0].homogenized(), seg[1].homogenized(), W, H);
            }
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
