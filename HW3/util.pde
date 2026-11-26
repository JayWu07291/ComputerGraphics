public void CGLine(float x1, float y1, float x2, float y2) {
    stroke(0);
    line(x1, y1, x2, y2);
}

public boolean outOfBoundary(float x, float y) {
    if (x < 0 || x >= width || y < 0 || y >= height)
        return true;
    return false;
}

public void drawPoint(float x, float y, color c) {
    int index = (int) y * width + (int) x;
    if (outOfBoundary(x, y))
        return;
    pixels[index] = c;
}

public float distance(Vector3 a, Vector3 b) {
    Vector3 c = a.sub(b);
    return sqrt(Vector3.dot(c, c));
}

boolean pnpoly(float x, float y, Vector3[] vertexes) {
    if (vertexes == null || vertexes.length < 3) return false;
    
    boolean result = false;
    
    for (int i = 0, j = vertexes.length - 1; i < vertexes.length; j = i++) {
        boolean intersect = ((vertexes[i].y > y) != (vertexes[j].y > y)) &&
            (x < (vertexes[j].x - vertexes[i].x) * (y - vertexes[i].y) / (vertexes[j].y - vertexes[i].y) + vertexes[i].x);
        if (intersect) {
            result = !result;
        }
    }
    return result;
}

public Vector3[] findBoundBox(Vector3[] v) {
    if (v == null || v.length == 0) {
        return new Vector3[] { new Vector3(0, 0, 0), new Vector3(-1, -1, 0) };
    }

    float minX = v[0].x;
    float maxX = v[0].x;
    float minY = v[0].y;
    float maxY = v[0].y;

    for (int i = 1; i < v.length; i++) {
        minX = min(minX, v[i].x);
        maxX = max(maxX, v[i].x);
        minY = min(minY, v[i].y);
        maxY = max(maxY, v[i].y);
    }
    Vector3 recordminV = new Vector3(minX, minY, 0);
    Vector3 recordmaxV = new Vector3(maxX, maxY, 0);
    Vector3[] result = { recordminV, recordmaxV };

    return result;

}

boolean isInside(Vector3 a, Vector3 b, Vector3 c) {
    return (b.x - a.x) * (c.y - a.y) <= (b.y - a.y) * (c.x - a.x);
}

Vector3 intersection(Vector3 a, Vector3 b, Vector3 p, Vector3 q) {
    float dcx = a.x - b.x;
    float dcy = a.y - b.y;
    float dpx = p.x - q.x;
    float dpy = p.y - q.y;

    float denominator = dcx * dpy - dcy * dpx;
    if (abs(denominator) < 1e-6) {
        return p;
    }

    float n1 = a.x * b.y - a.y * b.x;
    float n2 = p.x * q.y - p.y * q.x;

    float ix = (n1 * dpx - n2 * dcx) / denominator;
    float iy = (n1 * dpy - n2 * dcy) / denominator;

    return new Vector3(ix, iy, 0);
}

public Vector3[] Sutherland_Hodgman_algorithm(Vector3[] points, Vector3[] boundary) {
    ArrayList<Vector3> input = new ArrayList<Vector3>();
    ArrayList<Vector3> output = new ArrayList<Vector3>();
    for (int i = 0; i < points.length; i += 1) {
        input.add(points[i]);
    }

    for (int i = 0; i < boundary.length; i += 1) {
        if (input.size() == 0) {
            break;
        }
        
        Vector3 A = boundary[(i + boundary.length - 1) % boundary.length];
        Vector3 B = boundary[i];

        ArrayList<Vector3> nextList = new ArrayList<Vector3>();
        
        Vector3 P = input.get(input.size() - 1);
        for (Vector3 Q : input) {
            if (isInside(A, B, Q)) {
                if (!isInside(A, B, P)) {
                    nextList.add(intersection(A, B, P, Q));
                }
                nextList.add(Q);
            } else if (isInside(A, B, P)) {
                nextList.add(intersection(A, B, P, Q));
            }
            P = Q;
        }
        input = nextList;
    }

    output = input;

    Vector3[] result = new Vector3[output.size()];
    for (int i = 0; i < result.length; i += 1) {
        result[i] = output.get(i);
    }
    return result;
}

float edgeFunction(float ax, float ay, float bx, float by, float cx, float cy) {
    return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);
}

public float getDepth(float x, float y, Vector3[] vertex) {
    Vector3 A = vertex[0];
    Vector3 B = vertex[1];
    Vector3 C = vertex[2];

    float area = edgeFunction(A.x, A.y, B.x, B.y, C.x, C.y);
    if (abs(area) < 1e-6f) {
        return 1.0f;
    }

    float alpha = edgeFunction(B.x, B.y, C.x, C.y, x, y) / area;
    float beta  = edgeFunction(C.x, C.y, A.x, A.y, x, y) / area;
    float gamma = 1.0f - alpha - beta;

    return alpha * A.z + beta * B.z + gamma * C.z;
}

float[] barycentric(Vector3 P, Vector4[] verts) {

    Vector3 A = verts[0].homogenized();
    Vector3 B = verts[1].homogenized();
    Vector3 C = verts[2].homogenized();

    // TODO HW4
    // Calculate the barycentric coordinates of point P in the triangle verts using
    // the barycentric coordinate system.

    float[] result = { 0.0, 0.0, 0.0 };

    return result;
}
