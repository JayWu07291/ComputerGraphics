public class Camera extends GameObject {
    Matrix4 projection = new Matrix4();
    Matrix4 worldView = new Matrix4();
    int wid;
    int hei;
    float near;
    float far;

    Camera() {
        wid = 256;
        hei = 256;
        worldView.makeIdentity();
        projection.makeIdentity();
        transform.position = new Vector3(0, 0, -50);
        name = "Camera";
    }

    Matrix4 inverseProjection() {
        Matrix4 invProjection = Matrix4.Zero();
        float a = projection.m[0];
        float b = projection.m[5];
        float c = projection.m[10];
        float d = projection.m[11];
        float e = projection.m[14];
        invProjection.m[0] = 1.0f / a;
        invProjection.m[5] = 1.0f / b;
        invProjection.m[11] = 1.0f / e;
        invProjection.m[14] = 1.0f / d;
        invProjection.m[15] = -c / (d * e);
        return invProjection;
    }

    Matrix4 Matrix() {
        return projection.mult(worldView);
    }

    void setSize(int w, int h, float n, float f) {
        wid = w;
        hei = h;
        near = n;
        far = f;

        projection = Matrix4.Zero();
        float aspect = (float) wid / (float) hei;
        float fovRad = radians(GH_FOV);
        float scale = 1.0f / tan(fovRad * 0.5f);

        projection.m[0] = scale / aspect;
        projection.m[5] = scale;
        projection.m[10] = far / (far - near);
        projection.m[11] = -(far * near) / (far - near);
        projection.m[14] = 1.0f;
    }

    void setPositionOrientation(Vector3 pos, float rotX, float rotY) {
        worldView = Matrix4.RotX(rotX).mult(Matrix4.RotY(rotY)).mult(Matrix4.Trans(pos.mult(-1)));
    }

    void setPositionOrientation() {
        worldView = Matrix4.RotX(transform.rotation.x).mult(Matrix4.RotY(transform.rotation.y))
                .mult(Matrix4.Trans(transform.position.mult(-1)));
    }

    void setPositionOrientation(Vector3 pos, Vector3 lookat) {
        Vector3 top = Vector3.UnitY();
        Vector3 zAxis = lookat.sub(pos);

        if (zAxis.near_zero()) {
            zAxis = Vector3.UnitZ();
        } else {
            zAxis = zAxis.unit_vector();
        }

        Vector3 right = Vector3.cross(top, zAxis);
        if (right.near_zero()) {
            right = Vector3.cross(Vector3.UnitZ(), zAxis);
        }
        right = right.unit_vector();

        Vector3 up = Vector3.cross(zAxis, right).unit_vector();
        Matrix4 rotT = new Matrix4(right, up, zAxis);
        rotT.m[15] = 1.0f;
        worldView = rotT.mult(Matrix4.Trans(pos.mult(-1)));
    }
}
