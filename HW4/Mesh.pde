class Mesh {
    int NUM_VBOS=3;
    ArrayList<Vector3> verts=new ArrayList<Vector3>();
    ArrayList<Vector3> uvs=new ArrayList<Vector3>();
    ArrayList<Vector3> normals=new ArrayList<Vector3>();
    ArrayList<Triangle> triangles=new ArrayList<Triangle>();
    ArrayList<Vector4> tangents=new ArrayList<Vector4>();


    Mesh(String fname) {
        String[] fin = loadStrings(fname);
        if (fin == null) return;

        for (int i = 0; i < fin.length; i++) {
            String line = fin[i].trim();
            if (line.isEmpty() || line.startsWith("#")) continue;

            char first = line.charAt(0);
            if (first != 'v' && first != 'f') continue;

            String[] s = line.split("\\s+");
            String tag = s[0];
            if (tag.equals("v") && s.length >= 4) {
                verts.add(new Vector3(Float.parseFloat(s[1]), Float.parseFloat(s[2]), Float.parseFloat(s[3])));
            } else if (tag.equals("vt") && s.length >= 3) {
                uvs.add(new Vector3(Float.parseFloat(s[1]), Float.parseFloat(s[2]), 0.0f));
            } else if (tag.equals("vn") && s.length >= 4) {
                normals.add(new Vector3(Float.parseFloat(s[1]), Float.parseFloat(s[2]), Float.parseFloat(s[3])));
            } else if (tag.equals("f") && s.length >= 4 && !s[1].startsWith("*")) {
                int count = s.length - 1;
                int[] vIdx = new int[count];
                int[] tIdx = new int[count];
                int[] nIdx = new int[count];
                boolean hasSlashes = false;
                for (int k = 0; k < count; k++) {
                    if (s[k + 1].indexOf('/') >= 0) hasSlashes = true;
                }

                for (int k = 0; k < count; k++) {
                    String[] p = s[k + 1].split("/", -1);
                    vIdx[k] = resolveObjIndex(p[0], verts.size());
                    if (p.length > 1 && !p[1].isEmpty()) {
                        tIdx[k] = resolveObjIndex(p[1], uvs.size());
                    } else if (!hasSlashes && uvs.size() > 0) {
                        // Support meshes like quad.obj / ground.obj / tunnel.obj that list vt without '/' in f lines.
                        tIdx[k] = vIdx[k];
                    } else {
                        tIdx[k] = -1;
                    }
                    nIdx[k] = (p.length > 2 && !p[2].isEmpty()) ? resolveObjIndex(p[2], normals.size()) : -1;
                }

                // Fan-triangulate triangles, quads (e.g. cat.obj), and n-gons.
                for (int k = 1; k < count - 1; k++) {
                    addFace(vIdx[0], tIdx[0], nIdx[0],
                            vIdx[k], tIdx[k], nIdx[k],
                            vIdx[k + 1], tIdx[k + 1], nIdx[k + 1]);
                }
            }
        }
        if (normals.size() == 0) calcNormal();
        //calcTangent();
    }

    // Convert 1-based (or negative relative) OBJ index to 0-based index, or -1 if invalid.
    int resolveObjIndex(String token, int size) {
        if (token.isEmpty()) return -1;
        int idx = Integer.parseInt(token);
        if (idx > 0) return idx - 1;
        if (idx < 0) return size + idx;
        return -1;
    }

    void calcTangent() {
        Vector3[] tangent=new Vector3[verts.size()];
        Vector3[] bitangent=new Vector3[verts.size()];
        for (int i=0; i<tangent.length; i+=1) {
            tangent[i]=new Vector3();
            bitangent[i]=new Vector3();
        }
        for (int i=0; i<triangles.size(); i+=1) {
            int i0 = triangles.get(i).triangle[0];
            int i1 = triangles.get(i).triangle[1];
            int i2 = triangles.get(i).triangle[2];
            Vector3 p0 = verts.get(i0);
            Vector3 p1 = verts.get(i1);
            Vector3 p2 = verts.get(i2);
            Vector3 w0 = uvs.get(i0);
            Vector3 w1 = uvs.get(i1);
            Vector3 w2 = uvs.get(i2);

            Vector3 e1=p1.sub(p0);
            Vector3 e2=p2.sub(p0);
            float x1=w1.x-w0.x;
            float x2=w2.x-w0.x;
            float y1=w1.y-w0.y;
            float y2=w2.y-w0.y;

            float r=1.0/(x1*y2-x2*y1);
            Vector3 t=((e1.mult(y2)).sub(e2.mult(y1))).mult(r);
            Vector3 b=((e2.mult(x1)).sub(e1.mult(x2))).mult(r);

            tangent[i0]=tangent[i0].add(t);
            tangent[i1]=tangent[i1].add(t);
            tangent[i2]=tangent[i2].add(t);

            bitangent[i0]=bitangent[i0].add(b);
            bitangent[i1]=bitangent[i1].add(b);
            bitangent[i2]=bitangent[i2].add(b);
        }

        for (int i=0; i<verts.size(); i+=1) {
            Vector3 t=tangent[i];
            Vector3 b=bitangent[i];
            Vector3 n=normals.get(i);

            Vector4 tan=new Vector4((t.sub(n.mult(Vector3.dot(n, t)))).unit_vector(), 0);
            tan.w=(Vector3.dot(Vector3.cross(n, t), b)<0.0)?-1.0:1.0;
            tangents.add(tan);
        }
    }

    void calcNormal() {
        Vector3[] accum = new Vector3[verts.size()];
        for (int i = 0; i < accum.length; i++) {
            accum[i] = new Vector3();
        }
        for (Triangle t : triangles) {
            for (int j = 0; j < 3; j++) {
                accum[t.triangle[j]].plus(t.normal[j]);
            }
        }
        for (int i = 0; i < accum.length; i++) {
            normals.add(accum[i].unit_vector());
        }
        for (Triangle t : triangles) {
            for (int j = 0; j < 3; j++) {
                t.normal[j] = normals.get(t.triangle[j]);
            }
        }
    }

    void Draw() {
    }
    void debudDraw() {
    }

    void addFace(int a, int at, int an, int b, int bt, int bn, int c, int ct, int cn) {
        int nVerts = verts.size();
        if (a < 0 || a >= nVerts || b < 0 || b >= nVerts || c < 0 || c >= nVerts) return;

        Vector3 v1 = verts.get(a);
        Vector3 v2 = verts.get(b);
        Vector3 v3 = verts.get(c);
        Vector3[] vs = { v1, v2, v3 };
        Vector3 faceN = Vector3.cross(v2.sub(v1), v3.sub(v1)).unit_vector();

        int nNorms = normals.size();
        Vector3[] normal = {
            (an >= 0 && an < nNorms) ? normals.get(an) : faceN,
            (bn >= 0 && bn < nNorms) ? normals.get(bn) : faceN,
            (cn >= 0 && cn < nNorms) ? normals.get(cn) : faceN
        };

        int nUvs = uvs.size();
        Vector3[] us = (nUvs > 0) ? new Vector3[] {
            (at >= 0 && at < nUvs) ? uvs.get(at) : new Vector3(0, 0, 0),
            (bt >= 0 && bt < nUvs) ? uvs.get(bt) : new Vector3(0, 0, 0),
            (ct >= 0 && ct < nUvs) ? uvs.get(ct) : new Vector3(0, 0, 0)
        } : new Vector3[] { null, null, null };

        triangles.add(new Triangle(vs, us, normal, new int[] { a, b, c }));
    }


    @Override
        public String toString() {
        int c=1;
        String s=new String();
        for (Triangle t : triangles) {
            s+="Trangle"+ c+++":\n";
            s+=t.toString();
        }
        return s;
    }
}

class Triangle {
    Vector3[] verts;
    Vector3[] uvs;
    Vector3[] normal;
    int[] triangle;
    Triangle(Vector3[] verts, Vector3[] uvs, Vector3[] normal, int[] triangle) {
        this.verts=verts;
        this.uvs=uvs;
        this.normal=normal;
        this.triangle=triangle;
    }

    @Override
        public String toString() {
        String s="Vertices: \n";
        for (Vector3 v : verts) {
            s+=v.toString()+"\n";
        }
        s+="Uvs: \n";
        for (Vector3 v : uvs) {
            s+=v.toString()+"\n";
        }
        return s;
    }
}
