import java.awt.image.BufferedImage;
import java.io.File;
import java.util.Arrays;
import java.util.HashMap;
import javax.imageio.ImageIO;
import javax.swing.JFileChooser;
import javax.swing.filechooser.FileNameExtensionFilter;

public Vector4 renderer_size;
static public float GH_FOV = 45.0f;
static public float GH_NEAR_MIN = 1e-3f;
static public float GH_NEAR_MAX = 1e-1f;
static public float GH_FAR = 1000.0f;
static public Vector3 AMBIENT_LIGHT = new Vector3(0.3, 0.3, 0.3);

public boolean debug = false;

public float[] GH_DEPTH;
public PImage renderBuffer;

Engine engine;
Camera main_camera;
Vector3 cam_position;
Vector3 lookat;

Light basic_light;

float camYaw = 0, camPitch = 0, camDist = 50;
boolean camOrbitDirty = false;

void setup() {
    size(1000, 600);
    renderer_size = new Vector4(20, 50, 520, 550);

    cam_position = new Vector3(0, 0, -50);
    lookat = new Vector3(0, 0, 0);
    setDepthBuffer();
    main_camera = new Camera();
    engine = new Engine();
    engine.renderer.addGameObject(basic_light);
    engine.renderer.addGameObject(main_camera);

}

void setDepthBuffer() {
    int w = int(renderer_size.z - renderer_size.x);
    int h = int(renderer_size.w - renderer_size.y);
    if (renderBuffer == null || renderBuffer.width != w || renderBuffer.height != h) {
        renderBuffer = new PImage(w, h, RGB);
        GH_DEPTH = new float[w * h];
    }
    renderBuffer.loadPixels();
    Arrays.fill(GH_DEPTH, 1.0f);
    Arrays.fill(renderBuffer.pixels, color(250));
}

void draw() {
    background(255);

    engine.run();
    cameraControl();
}

String chooseFile(File initialDir, String description, String... extensions) {
    JFileChooser fileChooser = new JFileChooser();
    fileChooser.setCurrentDirectory((initialDir != null && initialDir.exists()) ? initialDir : new File("."));
    fileChooser.setFileSelectionMode(JFileChooser.FILES_ONLY);
    fileChooser.setFileFilter(new FileNameExtensionFilter(description, extensions));

    if (fileChooser.showOpenDialog(null) == JFileChooser.APPROVE_OPTION) {
        return fileChooser.getSelectedFile().getAbsolutePath();
    }
    return "";
}

String selectFile() {
    return chooseFile(new File(dataPath("Meshes")), "OBJ Files", "obj");
}

String selectImageFile() {
    return chooseFile(new File(dataPath("Textures")), "Image Files", "png", "jpg", "jpeg", "bmp");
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
    camOrbitDirty = true;
}

void mouseWheel(MouseEvent e) {
    if (engine.renderer.checkInBox(new Vector3(mouseX, mouseY, 0))) {
        camDist = constrain(camDist * (1 + e.getCount() * 0.1f), 1, 200);
        camOrbitDirty = true;
    }
}

void cameraControl() {
    if (keyPressed && (key == 'r' || key == 'R')) {
        lookat.setZero();
        camYaw = 0;
        camPitch = 0;
        camDist = 50;
        camOrbitDirty = true;
    }
    if (!camOrbitDirty) return;

    Vector3 offset = Matrix4.RotY(-camYaw).mult(Matrix4.RotX(camPitch)).MulDirection(new Vector3(0, 0, -camDist));
    cam_position = lookat.add(offset);
    main_camera.transform.position = cam_position.copy();
    float rx = (-camPitch % TWO_PI + TWO_PI) % TWO_PI;
    float ry = (camYaw % TWO_PI + TWO_PI) % TWO_PI;
    main_camera.transform.rotation = new Vector3(rx, ry, 0);
    if (engine.inspector.gameObject == main_camera) {
        engine.inspector.position_slider[0].setValue(constrain(cam_position.x, -50, 50));
        engine.inspector.position_slider[1].setValue(constrain(cam_position.y, -50, 50));
        engine.inspector.position_slider[2].setValue(constrain(cam_position.z, -50, 50));
        engine.inspector.rotation_slider[0].setValue(rx);
        engine.inspector.rotation_slider[1].setValue(ry);
        engine.inspector.rotation_slider[2].setValue(0);
    }
    main_camera.setPositionOrientation(cam_position, lookat);
    camOrbitDirty = false;
}
