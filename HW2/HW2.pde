import java.util.Arrays;

Engine engine;

void setup() {
    size(1000, 600);
    engine = new Engine();
}

void draw() {
    background(255);

    engine.run();

}

void keyPressed() {
    if (key == 's' || key == 'S') {
        engine.shapeRenderer.enableSSAA = !engine.shapeRenderer.enableSSAA;
    }
}
