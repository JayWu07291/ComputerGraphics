// Shared Phong illumination model used by Phong, Flat, Gouraud, and Texture shaders.
Vector4 computePhongLighting(Vector3 wPos, Vector3 wNormal, Vector3 albedo,
                             Vector3 Ka, float Kd, float Ks, float shininess) {
    Light light = basic_light;
    Vector3 N = wNormal.unit_vector();
    Vector3 L = light.transform.position.sub(wPos).unit_vector();
    Vector3 V = main_camera.transform.position.sub(wPos).unit_vector();

    Vector3 ambient = AMBIENT_LIGHT.product(Ka).product(albedo);
    float ndotl = Vector3.dot(N, L);
    float diffuseFactor = 0.0f;
    float specFactor = 0.0f;
    if (ndotl > 0.0f) {
        diffuseFactor = Kd * ndotl;
        // Reflection direction R = 2(N·L)N - L (unit length since N and L are normalized)
        Vector3 R = N.mult(2.0f * ndotl).sub(L);
        specFactor = Ks * pow(max(0.0f, Vector3.dot(R, V)), shininess);
    }

    Vector3 lightRGB = light.light_color.mult(light.intensity);
    Vector3 out = ambient.add(lightRGB.product(albedo).mult(diffuseFactor))
                         .add(lightRGB.mult(specFactor));

    return new Vector4(
        constrain(out.x, 0.0f, 1.0f),
        constrain(out.y, 0.0f, 1.0f),
        constrain(out.z, 0.0f, 1.0f),
        1.0f
    );
}

public class PhongVertexShader extends VertexShader {
    Vector4[][] main(Object[] attribute, Object[] uniform) {
        Vector3[] aVertexPosition = (Vector3[]) attribute[0];
        Vector3[] aVertexNormal = (Vector3[]) attribute[1];
        Matrix4 MVP = (Matrix4) uniform[0];
        Matrix4 M = (Matrix4) uniform[1];
        Matrix4 normalMat = (uniform.length > 2) ? (Matrix4) uniform[2] : M.Inverse().transposed();

        Vector4[] gl_Position = new Vector4[3];
        Vector4[] w_position = new Vector4[3];
        Vector4[] w_normal = new Vector4[3];

        for (int i = 0; i < 3; i++) {
            Vector4 pos4 = aVertexPosition[i].getVector4(1.0f);
            gl_Position[i] = MVP.mult(pos4);
            w_position[i] = M.mult(pos4);
            // Transform normal by (M^-1)^T so non-uniform scaling keeps normals perpendicular to surface.
            w_normal[i] = normalMat.MulDirection(aVertexNormal[i]).unit_vector().getVector4(0.0f);
        }

        return new Vector4[][] { gl_Position, w_position, w_normal };
    }
}

public class PhongFragmentShader extends FragmentShader {
    Vector4 main(Object[] varying) {
        Vector3 w_position = (Vector3) varying[1];
        Vector3 w_normal = (Vector3) varying[2];
        Vector3 albedo = (Vector3) varying[3];
        Vector3 kdksm = (Vector3) varying[4];
        Vector3 Ka = (varying.length > 5) ? (Vector3) varying[5] : new Vector3(0.3f, 0.3f, 0.3f);

        return computePhongLighting(w_position, w_normal, albedo, Ka, kdksm.x, kdksm.y, kdksm.z);
    }
}

public class FlatVertexShader extends VertexShader {
    Vector4[][] main(Object[] attribute, Object[] uniform) {
        Vector3[] aVertexPosition = (Vector3[]) attribute[0];
        Matrix4 MVP = (Matrix4) uniform[0];
        Matrix4 M = (Matrix4) uniform[1];
        Vector3 albedo = (Vector3) uniform[2];
        Vector3 Ka = (Vector3) uniform[3];
        Vector3 kdksm = (Vector3) uniform[4];

        Vector4[] gl_Position = new Vector4[3];
        Vector3[] wPos = new Vector3[3];
        for (int i = 0; i < 3; i++) {
            Vector4 pos4 = aVertexPosition[i].getVector4(1.0f);
            gl_Position[i] = MVP.mult(pos4);
            wPos[i] = M.mult(pos4).xyz();
        }

        // Evaluate lighting once per triangle at its world-space centroid using the geometric face normal.
        Vector3 faceNormal = Vector3.cross(wPos[1].sub(wPos[0]), wPos[2].sub(wPos[0])).unit_vector();
        Vector3 centroid = wPos[0].add(wPos[1]).add(wPos[2]).dive(3.0f);
        Vector4 faceColor = computePhongLighting(centroid, faceNormal, albedo, Ka, kdksm.x, kdksm.y, kdksm.z);

        Vector4[] v_color = { faceColor, faceColor, faceColor };
        return new Vector4[][] { gl_Position, v_color };
    }
}

public class FlatFragmentShader extends FragmentShader {
    Vector4 main(Object[] varying) {
        Vector4 c = (Vector4) varying[1];
        return new Vector4(constrain(c.x, 0.0f, 1.0f), constrain(c.y, 0.0f, 1.0f), constrain(c.z, 0.0f, 1.0f), 1.0f);
    }
}

public class GouraudVertexShader extends VertexShader {
    Vector4[][] main(Object[] attribute, Object[] uniform) {
        Vector3[] aVertexPosition = (Vector3[]) attribute[0];
        Vector3[] aVertexNormal = (Vector3[]) attribute[1];
        Matrix4 MVP = (Matrix4) uniform[0];
        Matrix4 M = (Matrix4) uniform[1];
        Matrix4 normalMat = (Matrix4) uniform[2];
        Vector3 albedo = (Vector3) uniform[3];
        Vector3 Ka = (Vector3) uniform[4];
        Vector3 kdksm = (Vector3) uniform[5];

        Vector4[] gl_Position = new Vector4[3];
        Vector4[] v_color = new Vector4[3];

        // Evaluate lighting per vertex using smooth normals; rasterizer interpolates the vertex colors.
        for (int i = 0; i < 3; i++) {
            Vector4 pos4 = aVertexPosition[i].getVector4(1.0f);
            gl_Position[i] = MVP.mult(pos4);
            Vector3 wPos = M.mult(pos4).xyz();
            Vector3 wNormal = normalMat.MulDirection(aVertexNormal[i]).unit_vector();
            v_color[i] = computePhongLighting(wPos, wNormal, albedo, Ka, kdksm.x, kdksm.y, kdksm.z);
        }

        return new Vector4[][] { gl_Position, v_color };
    }
}

public class GouraudFragmentShader extends FragmentShader {
    Vector4 main(Object[] varying) {
        Vector4 c = (Vector4) varying[1];
        return new Vector4(constrain(c.x, 0.0f, 1.0f), constrain(c.y, 0.0f, 1.0f), constrain(c.z, 0.0f, 1.0f), 1.0f);
    }
}

public class TextureVertexShader extends VertexShader {
    Vector4[][] main(Object[] attribute, Object[] uniform) {
        Vector3[] aVertexPosition = (Vector3[]) attribute[0];
        Vector3[] aVertexNormal = (Vector3[]) attribute[1];
        Vector3[] aVertexUV = (Vector3[]) attribute[2];
        Matrix4 MVP = (Matrix4) uniform[0];
        Matrix4 M = (Matrix4) uniform[1];
        Matrix4 normalMat = (Matrix4) uniform[2];

        Vector4[] gl_Position = new Vector4[3];
        Vector4[] w_position = new Vector4[3];
        Vector4[] w_normal = new Vector4[3];
        Vector4[] v_uv = new Vector4[3];

        for (int i = 0; i < 3; i++) {
            Vector4 pos4 = aVertexPosition[i].getVector4(1.0f);
            gl_Position[i] = MVP.mult(pos4);
            w_position[i] = M.mult(pos4);
            w_normal[i] = normalMat.MulDirection(aVertexNormal[i]).unit_vector().getVector4(0.0f);
            Vector3 uv = (aVertexUV != null && aVertexUV[i] != null) ? aVertexUV[i] : null;
            v_uv[i] = (uv != null) ? new Vector4(uv.x, uv.y, 0.0f, 0.0f) : new Vector4(0.0f, 0.0f, 0.0f, 0.0f);
        }

        return new Vector4[][] { gl_Position, w_position, w_normal, v_uv };
    }
}

public class TextureFragmentShader extends FragmentShader {
    Vector4 main(Object[] varying) {
        Vector3 w_position = (Vector3) varying[1];
        Vector3 w_normal = (Vector3) varying[2];
        Vector4 uv = (Vector4) varying[3];
        PImage texture = (PImage) varying[4];
        Vector3 fallbackAlbedo = (Vector3) varying[5];
        Vector3 Ka = (Vector3) varying[6];
        Vector3 kdksm = (Vector3) varying[7];
        boolean flipV = (varying.length > 8) ? (Boolean) varying[8] : true;

        Vector3 surfaceAlbedo = (texture != null && texture.width > 0 && texture.height > 0)
                ? sampleTextureBilinear(texture, uv.x, uv.y, flipV)
                : fallbackAlbedo;

        return computePhongLighting(w_position, w_normal, surfaceAlbedo, Ka, kdksm.x, kdksm.y, kdksm.z);
    }
}
