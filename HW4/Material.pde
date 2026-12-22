public abstract class Material {
    Vector3 albedo = new Vector3(0.9f, 0.9f, 0.9f);
    Vector3 Ka = new Vector3(0.3f, 0.3f, 0.3f);
    float Kd = 0.5f;
    float Ks = 0.5f;
    float m = 20.0f;
    Shader shader;

    Material() {
    }

    abstract Vector4[][] vertexShader(Triangle triangle, Matrix4 M);

    // Precomputed-matrix overload avoids recomputing MVP and normal matrix per triangle.
    Vector4[][] vertexShader(Triangle triangle, Matrix4 M, Matrix4 MVP, Matrix4 normalMat) {
        return vertexShader(triangle, M);
    }

    abstract Vector4 fragmentShader(Vector3 position, Vector4[] varing);

    void attachShader(Shader s) {
        shader = s;
    }
}

public class DepthMaterial extends Material {
    DepthMaterial() {
        shader = new Shader(new DepthVertexShader(), new DepthFragmentShader());
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M) {
        return vertexShader(triangle, M, main_camera.Matrix().mult(M), null);
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M, Matrix4 MVP, Matrix4 normalMat) {
        return shader.vertex.main(new Object[] { triangle.verts }, new Object[] { MVP });
    }

    Vector4 fragmentShader(Vector3 position, Vector4[] varing) {
        return shader.fragment.main(new Object[] { position });
    }
}

public class PhongMaterial extends Material {
    PhongMaterial() {
        shader = new Shader(new PhongVertexShader(), new PhongFragmentShader());
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M) {
        return vertexShader(triangle, M, main_camera.Matrix().mult(M), M.Inverse().transposed());
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M, Matrix4 MVP, Matrix4 normalMat) {
        return shader.vertex.main(
                new Object[] { triangle.verts, triangle.normal },
                new Object[] { MVP, M, normalMat });
    }

    Vector4 fragmentShader(Vector3 position, Vector4[] varing) {
        return shader.fragment.main(new Object[] {
                position, varing[0].xyz(), varing[1].xyz(), albedo, new Vector3(Kd, Ks, m), Ka
        });
    }
}

public class FlatMaterial extends Material {
    FlatMaterial() {
        shader = new Shader(new FlatVertexShader(), new FlatFragmentShader());
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M) {
        return vertexShader(triangle, M, main_camera.Matrix().mult(M), null);
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M, Matrix4 MVP, Matrix4 normalMat) {
        return shader.vertex.main(
                new Object[] { triangle.verts },
                new Object[] { MVP, M, albedo, Ka, new Vector3(Kd, Ks, m) });
    }

    Vector4 fragmentShader(Vector3 position, Vector4[] varing) {
        return shader.fragment.main(new Object[] { position, varing[0] });
    }
}

public class GouraudMaterial extends Material {
    GouraudMaterial() {
        shader = new Shader(new GouraudVertexShader(), new GouraudFragmentShader());
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M) {
        return vertexShader(triangle, M, main_camera.Matrix().mult(M), M.Inverse().transposed());
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M, Matrix4 MVP, Matrix4 normalMat) {
        return shader.vertex.main(
                new Object[] { triangle.verts, triangle.normal },
                new Object[] { MVP, M, normalMat, albedo, Ka, new Vector3(Kd, Ks, m) });
    }

    Vector4 fragmentShader(Vector3 position, Vector4[] varing) {
        return shader.fragment.main(new Object[] { position, varing[0] });
    }
}

public class TextureMaterial extends Material {
    PImage texture;
    String texturePath = "";
    boolean flipV = true;

    TextureMaterial() {
        shader = new Shader(new TextureVertexShader(), new TextureFragmentShader());
        setTexture(dataPath("Textures/checker.png"));
    }

    TextureMaterial(String path) {
        shader = new Shader(new TextureVertexShader(), new TextureFragmentShader());
        setTexture(path);
    }

    void setTexture(String path) {
        PImage loaded = loadTextureImage(path);
        if (loaded != null) {
            texture = loaded;
            texturePath = path;
            // Elon_Musk_head.obj exports top-left UVs (v=0 at image top); toggle anytime via Flip V.
            flipV = !new File(path).getName().equalsIgnoreCase("elon_musk_head.bmp");
            return;
        }
        String fallback = dataPath("Textures/checker.png");
        if (path == null || !path.equals(fallback)) {
            texture = loadTextureImage(fallback);
            texturePath = (texture != null) ? fallback : "";
            flipV = true;
        }
    }

    String getTextureName() {
        if (texturePath == null || texturePath.isEmpty()) return "none";
        return new File(texturePath).getName();
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M) {
        return vertexShader(triangle, M, main_camera.Matrix().mult(M), M.Inverse().transposed());
    }

    Vector4[][] vertexShader(Triangle triangle, Matrix4 M, Matrix4 MVP, Matrix4 normalMat) {
        return shader.vertex.main(
                new Object[] { triangle.verts, triangle.normal, triangle.uvs },
                new Object[] { MVP, M, normalMat });
    }

    Vector4 fragmentShader(Vector3 position, Vector4[] varing) {
        return shader.fragment.main(new Object[] {
                position, varing[0].xyz(), varing[1].xyz(), varing[2], texture, albedo, Ka, new Vector3(Kd, Ks, m), flipV
        });
    }
}

public enum MaterialEnum {
    DM, FM, GM, PM, TM;
}
