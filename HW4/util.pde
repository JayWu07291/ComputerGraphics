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
    Vector4 AW = verts[0];
    Vector4 BW = verts[1];
    Vector4 CW = verts[2];

    if (AW.w <= 1e-6f || BW.w <= 1e-6f || CW.w <= 1e-6f) {
        return new float[] { 0.0f, 0.0f, 0.0f };
    }

    Vector3 A = AW.homogenized();
    Vector3 B = BW.homogenized();
    Vector3 C = CW.homogenized();

    // Screen/NDC-space barycentric weights from signed triangle areas
    float area = edgeFunction(A.x, A.y, B.x, B.y, C.x, C.y);
    if (abs(area) < 1e-6f) {
        return new float[] { 0.0f, 0.0f, 0.0f };
    }

    float invArea = 1.0f / area;
    float alphaS = edgeFunction(B.x, B.y, C.x, C.y, P.x, P.y) * invArea;
    float betaS  = edgeFunction(C.x, C.y, A.x, A.y, P.x, P.y) * invArea;
    float gammaS = 1.0f - alphaS - betaS;

    // Perspective-correct weights: w_i = (lambda_s_i / clip_w_i) / sum(lambda_s_j / clip_w_j)
    float wa = alphaS / AW.w;
    float wb = betaS  / BW.w;
    float wc = gammaS / CW.w;
    float sum = wa + wb + wc;
    if (abs(sum) < 1e-6f) {
        return new float[] { 0.0f, 0.0f, 0.0f };
    }

    float invSum = 1.0f / sum;
    return new float[] { wa * invSum, wb * invSum, wc * invSum };
}

HashMap<String, PImage> textureCache = new HashMap<String, PImage>();

// Load PNG/JPG/JPEG/BMP textures via JDK ImageIO (supports 24-bit BMP unlike Processing loadImage).
PImage loadTextureImage(String path) {
    if (path == null || path.isEmpty()) return null;
    File file = new File(path);
    if (!file.exists()) {
        file = new File(dataPath(path));
    }
    if (!file.exists()) return null;

    String key = file.getAbsolutePath();
    if (textureCache.containsKey(key)) {
        return textureCache.get(key);
    }

    try {
        BufferedImage buffered = ImageIO.read(file);
        if (buffered == null) {
            println("Unsupported image format: " + key);
            return null;
        }
        int w = buffered.getWidth();
        int h = buffered.getHeight();
        PImage img = new PImage(w, h, RGB);
        buffered.getRGB(0, 0, w, h, img.pixels, 0, w);
        img.updatePixels();
        img.loadPixels();
        textureCache.put(key, img);
        return img;
    } catch (Exception ex) {
        println("Failed to load texture: " + key + " (" + ex.getMessage() + ")");
        return null;
    }
}

// Auto-match data/Textures/<modelName>.{png,jpg,jpeg,bmp}, falling back to checker.png.
String resolveDefaultTexture(String modelName) {
    File texDir = new File(dataPath("Textures"));
    if (modelName != null && !modelName.isEmpty() && texDir.isDirectory()) {
        String[] exts = { ".png", ".jpg", ".jpeg", ".bmp" };
        File[] files = texDir.listFiles();
        if (files != null) {
            String target = modelName.toLowerCase();
            for (String ext : exts) {
                for (File f : files) {
                    if (f.isFile() && f.getName().toLowerCase().equals(target + ext)) {
                        return f.getAbsolutePath();
                    }
                }
            }
        }
    }
    return dataPath("Textures/checker.png");
}

// Repeat-wrap UVs, optionally flip V (OBJ bottom-left -> PImage top-left), and bilinearly sample pixels[].
Vector3 sampleTextureBilinear(PImage tex, float u, float v) {
    return sampleTextureBilinear(tex, u, v, true);
}

Vector3 sampleTextureBilinear(PImage tex, float u, float v, boolean flipV) {
    u = u - floor(u);
    v = v - floor(v);
    if (u >= 1.0f) u = 0.0f;
    if (v >= 1.0f) v = 0.0f;
    float tv = flipV ? (1.0f - v) : v;

    int w = tex.width;
    int h = tex.height;
    float fx = u * (w - 1);
    float fy = tv * (h - 1);
    int x0 = (int) fx;
    int y0 = (int) fy;
    int x1 = min(x0 + 1, w - 1);
    int y1 = min(y0 + 1, h - 1);
    float tx = fx - x0;
    float ty = fy - y0;

    int[] px = tex.pixels;
    int r0 = y0 * w;
    int r1 = y1 * w;
    int c00 = px[r0 + x0];
    int c10 = px[r0 + x1];
    int c01 = px[r1 + x0];
    int c11 = px[r1 + x1];

    float w00 = (1.0f - tx) * (1.0f - ty);
    float w10 = tx * (1.0f - ty);
    float w01 = (1.0f - tx) * ty;
    float w11 = tx * ty;
    float inv255 = 1.0f / 255.0f;

    float r = (w00 * ((c00 >> 16) & 0xFF) + w10 * ((c10 >> 16) & 0xFF)
             + w01 * ((c01 >> 16) & 0xFF) + w11 * ((c11 >> 16) & 0xFF)) * inv255;
    float g = (w00 * ((c00 >> 8) & 0xFF)  + w10 * ((c10 >> 8) & 0xFF)
             + w01 * ((c01 >> 8) & 0xFF)  + w11 * ((c11 >> 8) & 0xFF)) * inv255;
    float b = (w00 * (c00 & 0xFF)         + w10 * (c10 & 0xFF)
             + w01 * (c01 & 0xFF)         + w11 * (c11 & 0xFF)) * inv255;
    return new Vector3(r, g, b);
}

Vector3 interpolation(float[] abg, Vector3[] v) {
    return v[0].mult(abg[0]).add(v[1].mult(abg[1])).add(v[2].mult(abg[2]));
}

Vector4 interpolation(float[] abg, Vector4[] v) {
    return v[0].mult(abg[0]).add(v[1].mult(abg[1])).add(v[2].mult(abg[2]));
}

float interpolation(float[] abg, float[] v) {
    return v[0] * abg[0] + v[1] * abg[1] + v[2] * abg[2];
}
