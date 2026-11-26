import javax.swing.JFileChooser;
import javax.swing.filechooser.FileNameExtensionFilter;

public Vector4 renderer_size;
static public float GH_FOV = 45.0f;
static public float GH_NEAR_MIN = 1e-3f;
static public float GH_NEAR_MAX = 1e-1f;
static public float GH_FAR = 1000.0f;

public boolean debug = true;

public float[] GH_DEPTH;
public PImage renderBuffer;

Engine engine;
Camera main_camera;
Vector3 cam_position;
Vector3 lookat;

float camYaw = 0, camPitch = 0, camDist = 10;

void setup() {
    size(1000, 600);
    renderer_size = new Vector4(20, 50, 520, 550);
    cam_position = new Vector3(0, 0, -10);
    lookat = new Vector3(0, 0, 0);
    setDepthBuffer();
    main_camera = new Camera();
    engine = new Engine();

}

void setDepthBuffer(){
    renderBuffer = new PImage(int(renderer_size.z - renderer_size.x) , int(renderer_size.w - renderer_size.y));
    GH_DEPTH = new float[int(renderer_size.z - renderer_size.x) * int(renderer_size.w - renderer_size.y)];
    for(int i = 0 ; i < GH_DEPTH.length;i++){
        GH_DEPTH[i] = 1.0;
        renderBuffer.pixels[i] = color(1.0*250);
    }
}

void draw() {
    background(255);

    engine.run();
    cameraControl();
}

String selectFile() {
    JFileChooser fileChooser = new JFileChooser();
    fileChooser.setCurrentDirectory(new File("."));
    fileChooser.setFileSelectionMode(JFileChooser.FILES_ONLY);
    FileNameExtensionFilter filter = new FileNameExtensionFilter("Obj Files", "obj");
    fileChooser.setFileFilter(filter);

    int result = fileChooser.showOpenDialog(null);
    if (result == JFileChooser.APPROVE_OPTION) {
        String filePath = fileChooser.getSelectedFile().getAbsolutePath();
        return filePath;
    }
    return "";
}

void mouseDragged(MouseEvent e) {
    if (!engine.renderer.checkInBox(new Vector3(mouseX, mouseY, 0))) return;
    float dx = mouseX - pmouseX, dy = mouseY - pmouseY;
    if (mouseButton == RIGHT || (mouseButton == CENTER && e.isShiftDown())) {
        float[] m = main_camera.worldView.m;
        float s = camDist * 0.002f;
        lookat.minus(new Vector3(m[0], m[1], m[2]).mult(dx * s));
        lookat.plus(new Vector3(m[4], m[5], m[6]).mult(dy * s));
    } else {
        camYaw += dx * 0.01f;
        camPitch = constrain(camPitch + dy * 0.01f, radians(-89), radians(89));
    }
}
void mouseWheel(MouseEvent e) {
    if (engine.renderer.checkInBox(new Vector3(mouseX, mouseY, 0)))
        camDist = constrain(camDist * (1 + e.getCount() * 0.1f), 1, 200);
}
void cameraControl() {
    if (keyPressed && (key == 'r' || key == 'R')) { lookat.setZero(); camYaw = camPitch = 0; camDist = 10; }
    Vector3 offset = Matrix4.RotY(-camYaw).mult(Matrix4.RotX(camPitch)).MulDirection(new Vector3(0, 0, -camDist));
    cam_position = lookat.add(offset);
    main_camera.setPositionOrientation(cam_position, lookat);
}
