
#include <TFT_eSPI.h>
#include <SPI.h>
#include <math.h>
#include <HCSR04.h>

// ============================================
// ULTRASONIC SENSOR
// ============================================

#define TRIG_PIN 25
#define ECHO_PIN 26

UltraSonicDistanceSensor distanceSensor(TRIG_PIN, ECHO_PIN);

const unsigned long SENSOR_INTERVAL = 100;

unsigned long lastSensorReading = 0;

float currentDistance = -1;


// Forward declaration.
struct Firefly;

// ============================================
// DISPLAY
// ============================================

TFT_eSPI tft = TFT_eSPI();
TFT_eSprite canvas = TFT_eSprite(&tft);

const int SCREEN_W = 240;
const int SCREEN_H = 135;

uint16_t BG_COLOR;

// ============================================
// FIREFLY SETTINGS
// ============================================

const int NUM_FIREFLIES = 10;
const int MAX_SPARKLES = 24;

const int NORMAL = 0;
const int ENTERING = 1;
const int LEAVING = 2;

const unsigned long TRANSITION_DURATION = 1800;
const unsigned long RELEASE_STAGGER = 350;

// ============================================
// TRANSITION MANAGEMENT
// ============================================

int outgoingQueue[NUM_FIREFLIES];

int queueCount = 0;
int queueNext = 0;

bool releaseInProgress = false;

unsigned long nextOutgoingStart = 0;

// ============================================
// MODE BUTTONS
// ============================================

const int BUTTON_CATCH = 0;
const int BUTTON_RELEASE = 35;

const unsigned long DEBOUNCE_DELAY = 50;

bool catchMode = true;

struct ButtonState {
  int pin;
  int lastReading;
  int stableState;
  unsigned long lastChangeTime;
};

ButtonState catchButton = {
  BUTTON_CATCH, HIGH, HIGH, 0
};

ButtonState releaseButton = {
  BUTTON_RELEASE, HIGH, HIGH, 0
};

// ============================================
// HELPER FUNCTIONS
// ============================================

float randomFloat(float minimum, float maximum) {
  return minimum +
    (maximum - minimum) * random(0, 10000) / 10000.0;
}

uint16_t blendColor(int r, int g, int b, float amount) {
  amount = constrain(amount, 0.0, 1.0);

  int bgR = 8;
  int bgG = 20;
  int bgB = 33;

  int newR = bgR + (r - bgR) * amount;
  int newG = bgG + (g - bgG) * amount;
  int newB = bgB + (b - bgB) * amount;

  return tft.color565(newR, newG, newB);
}

float smoothStep(float edge0, float edge1, float value) {
  float t = constrain(
    (value - edge0) / (edge1 - edge0),
    0.0, 1.0
  );

  return t * t * (3.0 - 2.0 * t);
}

// Forward declaration.
void addSparkle(float x, float y, int r, int g, int b);

// ============================================
// SPARKLE
// ============================================

struct Sparkle {
  float x, y;
  float vx, vy;

  float life;
  float maxLife;
  float size;

  int red, green, blue;

  bool active;

  Sparkle() {
    active = false;
  }

  void update(float dt) {
    if (!active) return;

    x += vx * dt;
    y += vy * dt;

    vx *= pow(0.97, dt);
    vy *= pow(0.97, dt);

    life -= dt;

    if (life <= 0) {
      active = false;
    }
  }

  void display() {
    if (!active) return;

    float brightness = constrain(life / maxLife, 0.0, 1.0);

    uint16_t c = blendColor(
      red, green, blue, brightness
    );

    int px = (int)x;
    int py = (int)y;

    canvas.drawPixel(px, py, c);

    if (size > 2) {
      canvas.drawPixel(px - 1, py, c);
      canvas.drawPixel(px + 1, py, c);
      canvas.drawPixel(px, py - 1, c);
      canvas.drawPixel(px, py + 1, c);
    }
  }
};

// ============================================
// FIREFLY
// ============================================

struct Firefly {
  float x, y;

  float vx, vy;
  float direction;

  float phase;
  float pulseSpeed;
  float wingPhase;

  float flashCooldown;
  float flashDuration;

  float glowSize;

  int red, green, blue;

  // New transition properties.

  bool active;

  int transitionState;

  float startX, startY;
  float targetX, targetY;

  unsigned long transitionStartTime;

  Firefly() {
    x = SCREEN_W / 2;
    y = SCREEN_H / 2;

    vx = 0;
    vy = 0;

    direction = 0;

    phase = 0;
    pulseSpeed = 0.05;
    wingPhase = 0;

    flashCooldown = 2000;
    flashDuration = 0;

    glowSize = 18;

    red = 220;
    green = 255;
    blue = 85;

    active = false;
    transitionState = NORMAL;

    startX = 0;
    startY = 0;

    targetX = 0;
    targetY = 0;

    transitionStartTime = 0;
  }

  // ----------------------------------------
  // INITIALIZE FIREFLY
  // ----------------------------------------

  void initialize(int index) {
    x = (index + 0.5) *
      (SCREEN_W / (float)NUM_FIREFLIES)
      + randomFloat(-5, 5);

    y = randomFloat(15, SCREEN_H - 15);

    direction = randomFloat(0, TWO_PI);

    vx = cos(direction) * 0.25;
    vy = sin(direction) * 0.25;

    phase = randomFloat(0, TWO_PI);
    pulseSpeed = randomFloat(0.035, 0.075);
    wingPhase = randomFloat(0, TWO_PI);

    glowSize = randomFloat(16, 21);

    flashCooldown = randomFloat(1000, 4500);
    flashDuration = 0;

    float choice = randomFloat(0, 1);

    if (choice < 0.80) {
      red = 220;
      green = 255;
      blue = 85;
    }
    else if (choice < 0.95) {
      red = 70;
      green = 255;
      blue = 100;
    }
    else {
      red = 90;
      green = 190;
      blue = 255;
    }

    active = true;
    transitionState = NORMAL;
  }

  // ----------------------------------------
  // START INCOMING TRANSITION
  // ----------------------------------------

  void startIncoming() {

    transitionState = ENTERING;

    // Start just above the display.

    x = randomFloat(20, SCREEN_W - 20);
    y = -22;

    startX = x;
    startY = y;

    // Choose a destination inside the display.

    targetX = randomFloat(20, SCREEN_W - 20);
    targetY = randomFloat(20, SCREEN_H - 20);

    transitionStartTime = millis();

    vx = targetX - startX;
    vy = targetY - startY;
  }

  // ----------------------------------------
  // START OUTGOING TRANSITION
  // ----------------------------------------

  void startOutgoing() {

    if (!active || transitionState != NORMAL) {
      return;
    }

    transitionState = LEAVING;

    startX = x;
    startY = y;

    // Fly upward and slightly sideways.

    targetX = constrain(
      x + randomFloat(-35, 35),
      10,
      SCREEN_W - 10
    );

    targetY = -25;

    transitionStartTime = millis();

    vx = targetX - startX;
    vy = targetY - startY;
  }

  // ----------------------------------------
  // UPDATE TRANSITION
  // ----------------------------------------

  bool updateTransition() {

    float progress =
      (millis() - transitionStartTime) /
      (float)TRANSITION_DURATION;

    progress = constrain(progress, 0.0, 1.0);

    float eased = smoothStep(0, 1, progress);

    float previousX = x;
    float previousY = y;

    x = startX + (targetX - startX) * eased;
    y = startY + (targetY - startY) * eased;

    // Keep the firefly facing its travel direction.

    vx = x - previousX;
    vy = y - previousY;

    // Continue wing and light animation.

    phase += pulseSpeed;
    wingPhase += 0.16;

    if (progress >= 1.0) {

      if (transitionState == ENTERING) {

        transitionState = NORMAL;

        vx = randomFloat(-0.25, 0.25);
        vy = randomFloat(-0.25, 0.25);

        direction = randomFloat(0, TWO_PI);
      }

      return true;
    }

    return false;
  }

  // ----------------------------------------
  // NORMAL MOVEMENT
  // ----------------------------------------

  void update(float dt, float dtMs) {

    if (!active) return;

    // Transitioning fireflies do not wander.

    if (transitionState != NORMAL) {
      return;
    }

    // Random movement.

    direction += randomFloat(-0.035, 0.035) * dt;

    vx += cos(direction) * 0.025 * dt;
    vy += sin(direction) * 0.025 * dt;

    vx *= pow(0.985, dt);
    vy *= pow(0.985, dt);

    float speed = sqrt(vx * vx + vy * vy);

    float maxSpeed = 0.85;

    if (speed > maxSpeed) {
      vx = vx / speed * maxSpeed;
      vy = vy / speed * maxSpeed;
    }

    x += vx * dt;
    y += vy * dt;

    // Wrap around screen edges.

    if (x < -22) x = SCREEN_W + 22;
    if (x > SCREEN_W + 22) x = -22;

    if (y < -22) y = SCREEN_H + 22;
    if (y > SCREEN_H + 22) y = -22;

    // Light animation.

    phase += pulseSpeed * dt;
    wingPhase += 0.16 * dt;

    flashCooldown -= dtMs;

    if (flashCooldown <= 0) {

      flashDuration = randomFloat(180, 400);

      flashCooldown = randomFloat(1800, 5000);

      if (randomFloat(0, 1) < 0.45) {

        int count = random(1, 4);

        for (int i = 0; i < count; i++) {
          addSparkle(x, y, red, green, blue);
        }
      }
    }

    if (flashDuration > 0) {

      flashDuration -= dtMs;

      if (flashDuration < 0) {
        flashDuration = 0;
      }
    }
  }

  // ----------------------------------------
  // BRIGHTNESS
  // ----------------------------------------

  float brightness() {

    float pulse = (sin(phase) + 1.0) / 2.0;

    // Keep the fireflies very bright while retaining a subtle pulse.
    float light = 0.90 + pulse * 0.10;

    if (flashDuration > 0) {
      light = 1.0;
    }

    return constrain(light, 0.0, 1.0);
  }
};

// ============================================
// GLOBAL OBJECTS
// ============================================

Firefly fireflies[NUM_FIREFLIES];
Sparkle sparkles[MAX_SPARKLES];

unsigned long lastFrame = 0;

// ============================================
// COUNT ACTIVE FIREFLIES
// ============================================

int activeFireflyCount() {

  int count = 0;

  for (int i = 0; i < NUM_FIREFLIES; i++) {
    if (fireflies[i].active) {
      count++;
    }
  }

  return count;
}

// ============================================
// ADD ONE INCOMING FIREFLY
// ============================================

bool addIncomingFirefly(int r = -1, int g = -1, int b = -1) {

  for (int i = 0; i < NUM_FIREFLIES; i++) {

    if (!fireflies[i].active) {

      fireflies[i].initialize(i);

      // If RGB values were received, use those colors.
      if (r >= 0 && g >= 0 && b >= 0) {
        fireflies[i].red = r;
        fireflies[i].green = g;
        fireflies[i].blue = b;
      }

      fireflies[i].startIncoming();

      Serial.print("Incoming firefly color: ");
      Serial.print(fireflies[i].red);
      Serial.print(", ");
      Serial.print(fireflies[i].green);
      Serial.print(", ");
      Serial.println(fireflies[i].blue);

      return true;
    }
  }

  Serial.println("Display full. Cannot add firefly.");

  return false;
}

// ============================================
// START ONE OUTGOING FIREFLY
// ============================================

bool startOneOutgoing() {

  for (int i = 0; i < NUM_FIREFLIES; i++) {

    if (fireflies[i].active &&
        fireflies[i].transitionState == NORMAL) {

      fireflies[i].startOutgoing();

      Serial.println("Firefly leaving display.");

      return true;
    }
  }

  Serial.println("No available firefly to release.");

  return false;
}

// ============================================
// START RELEASE OF ALL FIREFLIES
// ============================================

void startReleaseAll() {

  if (releaseInProgress) {
    Serial.println("Release already in progress.");
    return;
  }

  queueCount = 0;
  queueNext = 0;

  // Store the indices of active fireflies.

  for (int i = 0; i < NUM_FIREFLIES; i++) {

    if (fireflies[i].active &&
        fireflies[i].transitionState == NORMAL) {

      outgoingQueue[queueCount] = i;
      queueCount++;
    }
  }

  if (queueCount == 0) {
    Serial.println("No fireflies to release.");
    Serial.println("RELEASE_DONE");
    return;
  }

  releaseInProgress = true;

  nextOutgoingStart = millis();

  Serial.print("Starting release of ");
  Serial.print(queueCount);
  Serial.println(" fireflies.");
}

// ============================================
// UPDATE RELEASE QUEUE
// ============================================

void updateReleaseQueue() {

  if (!releaseInProgress) return;

  // Start another firefly after the stagger delay.

  if (queueNext < queueCount &&
      millis() >= nextOutgoingStart) {

    int index = outgoingQueue[queueNext];

    if (fireflies[index].active &&
        fireflies[index].transitionState == NORMAL) {

      fireflies[index].startOutgoing();
    }

    queueNext++;

    nextOutgoingStart = millis() + RELEASE_STAGGER;
  }
}

// ============================================
// CREATE SPARKLE
// ============================================

void addSparkle(float x, float y, int r, int g, int b) {

  for (int i = 0; i < MAX_SPARKLES; i++) {

    if (!sparkles[i].active) {

      float angle = randomFloat(0, TWO_PI);
      float speed = randomFloat(0.2, 0.8);

      sparkles[i].x = x;
      sparkles[i].y = y;

      sparkles[i].vx = cos(angle) * speed;
      sparkles[i].vy = sin(angle) * speed;

      sparkles[i].maxLife = randomFloat(15, 35);
      sparkles[i].life = sparkles[i].maxLife;

      sparkles[i].size = randomFloat(1, 3);

      sparkles[i].red = r;
      sparkles[i].green = g;
      sparkles[i].blue = b;

      sparkles[i].active = true;

      return;
    }
  }
}

// ============================================
// DRAW GLOW
// ============================================

void drawGlow(Firefly &f) {

  float brightness = f.brightness();

  float angle = atan2(f.vy, f.vx);

  float glowX = f.x - cos(angle) * 5;
  float glowY = f.y - sin(angle) * 5;

  int cx = (int)glowX;
  int cy = (int)glowY;

  // Larger, brighter glow.
  for (int radius = (int)f.glowSize;
       radius >= 2;
       radius -= 1) {

    float strength =
      brightness *
      (1.0 - radius / (f.glowSize + 2.0));

    strength = constrain(strength * 1.8, 0.0, 1.0);

    uint16_t c = blendColor(
      f.red, f.green, f.blue, strength
    );

    canvas.fillCircle(cx, cy, radius, c);
  }
}

// ============================================
// DRAW WINGS
// ============================================

void drawWings(Firefly &f, float angle) {

  uint16_t wingColor = tft.color565(24, 43, 43);

  float flutter = sin(f.wingPhase) * 0.25;

  float cosA = cos(angle);
  float sinA = sin(angle);

  for (int pair = 0; pair < 3; pair++) {

    float localX = -1 - pair * 2.5;

    float upperY1 = -1;
    float upperY2 = -5 - flutter * 5;

    float lowerY1 = 1;
    float lowerY2 = 5 + flutter * 5;

    float ux1 = f.x + cosA * localX - sinA * upperY1;
    float uy1 = f.y + sinA * localX + cosA * upperY1;

    float ux2 = f.x + cosA * (localX - 2) - sinA * upperY2;
    float uy2 = f.y + sinA * (localX - 2) + cosA * upperY2;

    float lx1 = f.x + cosA * localX - sinA * lowerY1;
    float ly1 = f.y + sinA * localX + cosA * lowerY1;

    float lx2 = f.x + cosA * (localX - 2) - sinA * lowerY2;
    float ly2 = f.y + sinA * (localX - 2) + cosA * lowerY2;

    canvas.drawLine(
      (int)ux1, (int)uy1,
      (int)ux2, (int)uy2,
      wingColor
    );

    canvas.drawLine(
      (int)lx1, (int)ly1,
      (int)lx2, (int)ly2,
      wingColor
    );
  }
}

// ============================================
// DRAW BODY
// ============================================

void drawBody(Firefly &f, float angle) {

  float c = cos(angle);
  float s = sin(angle);

  uint16_t bodyColor = tft.color565(5, 13, 18);
  uint16_t detailColor = tft.color565(30, 42, 40);

  // Abdomen.

  canvas.fillCircle(
    (int)(f.x - c * 6),
    (int)(f.y - s * 6),
    3,
    bodyColor
  );

  canvas.drawLine(
    (int)(f.x - c * 8 - s * 2),
    (int)(f.y - s * 8 + c * 2),
    (int)(f.x - c * 8 + s * 2),
    (int)(f.y - s * 8 - c * 2),
    detailColor
  );

  // Thorax.

  canvas.fillCircle(
    (int)f.x,
    (int)f.y,
    2,
    bodyColor
  );

  // Head.

  canvas.fillCircle(
    (int)(f.x + c * 4),
    (int)(f.y + s * 4),
    2,
    bodyColor
  );

  // Antennae.

  float headX = f.x + c * 5;
  float headY = f.y + s * 5;

  canvas.drawLine(
    (int)headX,
    (int)headY,
    (int)(headX + c * 3 - s * 2),
    (int)(headY + s * 3 + c * 2),
    detailColor
  );

  canvas.drawLine(
    (int)headX,
    (int)headY,
    (int)(headX + c * 3 + s * 2),
    (int)(headY + s * 3 - c * 2),
    detailColor
  );
}

// ============================================
// DRAW BRIGHT ABDOMEN
// ============================================

void drawAbdomenLight(Firefly &f) {

  float angle = atan2(f.vy, f.vx);

  float brightness = f.brightness();

  float c = cos(angle);
  float s = sin(angle);

  int abdomenX = (int)(f.x - c * 6);
  int abdomenY = (int)(f.y - s * 6);

  // Bright outer abdomen.
  uint16_t coreColor = tft.color565(
    255, 255, 120
  );

  // Nearly white center.
  uint16_t innerColor = tft.color565(
    255, 255, 230
  );

  canvas.fillCircle(
    abdomenX,
    abdomenY,
    4,
    coreColor
  );

  canvas.fillCircle(
    abdomenX,
    abdomenY,
    2,
    innerColor
  );

  canvas.drawPixel(
    abdomenX,
    abdomenY,
    tft.color565(255, 255, 255)
  );
}

// ============================================
// DRAW COMPLETE FIREFLY
// ============================================

void drawFirefly(Firefly &f) {

  float angle = atan2(f.vy, f.vx);

  drawGlow(f);
  drawWings(f, angle);
  drawBody(f, angle);
  drawAbdomenLight(f);
}

// ============================================
// CATCH/RELEASE BUTTONS
// ============================================

bool buttonPressed(ButtonState &button) {

  int reading = digitalRead(button.pin);

  if (reading != button.lastReading) {

    button.lastChangeTime = millis();

    button.lastReading = reading;
  }

  if (millis() - button.lastChangeTime > DEBOUNCE_DELAY) {

    if (reading != button.stableState) {

      button.stableState = reading;

      // A button press is LOW.
      if (button.stableState == LOW) {
        return true;
      }
    }
  }

  return false;
}


void readModeButtons() {

  if (buttonPressed(catchButton)) {

    catchMode = true;

    Serial.println("MODE,CATCH");
    Serial.println("Mode selected: CATCH");
  }

  if (buttonPressed(releaseButton)) {

    catchMode = false;

    Serial.println("MODE,RELEASE");
    Serial.println("Mode selected: RELEASE");
  }
}

// ============================================
// SERIAL COMMANDS
// ============================================

void readSerialCommands() {

  while (Serial.available() > 0) {

    String command = Serial.readStringUntil('\n');

    command.trim();
    command.toUpperCase();

    if (command.startsWith("CATCH,")) {

      int firstComma = command.indexOf(',');
      int secondComma = command.indexOf(',', firstComma + 1);
      int thirdComma = command.indexOf(',', secondComma + 1);

      if (secondComma > 0 && thirdComma > 0) {

        int r = command.substring(firstComma + 1, secondComma).toInt();
        int g = command.substring(secondComma + 1, thirdComma).toInt();
        int b = command.substring(thirdComma + 1).toInt();

        addIncomingFirefly(r, g, b);
      }

    } else if (command == "CATCH") {

      addIncomingFirefly();

    } else if (command == "RELEASE") {

      startReleaseAll();

    } else if (command == "STATUS") {

      if (catchMode) {
        Serial.println("MODE,CATCH");
      } else {
        Serial.println("MODE,RELEASE");
      }

    } else if (command == "OUT") {

      startOneOutgoing();

    } else {

      if (command.length() > 0) {
        Serial.print("Unknown command: ");
        Serial.println(command);
      }
    }
  }
}

// ============================================
// DISTANCE SENSOR READINGS
// ============================================

void updateDistanceSensor() {

  if (millis() - lastSensorReading < SENSOR_INTERVAL) {
    return;
  }

  lastSensorReading = millis();

  double distance = distanceSensor.measureDistanceCm();

  // Ignore invalid readings.
  if (distance <= 0 || distance > 200) {
    return;
  }

  currentDistance = distance;

  // Send distance to Processing.
  Serial.print("DIST,");
  Serial.println(currentDistance, 1);
}

// ============================================
// SETUP
// ============================================

void setup() {

  Serial.begin(115200);
  Serial.setTimeout(30);

  // Configure mode buttons.
  pinMode(BUTTON_CATCH, INPUT_PULLUP);
  pinMode(BUTTON_RELEASE, INPUT);

  // Initialize button states.
  catchButton.lastReading = digitalRead(BUTTON_CATCH);
  catchButton.stableState = catchButton.lastReading;

  releaseButton.lastReading = digitalRead(BUTTON_RELEASE);
  releaseButton.stableState = releaseButton.lastReading;

  randomSeed(micros());

  tft.init();
  tft.setRotation(1);

  BG_COLOR = tft.color565(8, 20, 33);

  tft.fillScreen(BG_COLOR);

  // Create the off-screen drawing buffer.

  canvas.setColorDepth(16);

  if (canvas.createSprite(SCREEN_W, SCREEN_H) == nullptr) {

    tft.println("Sprite allocation failed!");

    while (true) {
      delay(1000);
    }
  }

  canvas.fillSprite(BG_COLOR);

  // Initialize the original 10 fireflies.

  for (int i = 0; i < NUM_FIREFLIES; i++) {
    fireflies[i].initialize(i);
  }

  lastFrame = millis();

  Serial.println("Firefly display ready.");
  Serial.println("Commands: CATCH, OUT, RELEASE");

  // Default mode when the TTGO starts.
  catchMode = true;
  Serial.println("MODE,CATCH");
}

// ============================================
// MAIN LOOP
// ============================================

void loop() {

  unsigned long now = millis();

  float dtMs = now - lastFrame;
  lastFrame = now;

  float dt = constrain(dtMs / 16.67, 0.2, 3.0);

  // Read physical mode buttons.
  readModeButtons();

  // Read distance sensor and send to Processing.
  updateDistanceSensor();

  // Read commands from Processing.
  readSerialCommands();

  // Start staggered outgoing animations.

  updateReleaseQueue();

  // Draw the complete frame off-screen.

  canvas.fillSprite(BG_COLOR);

  for (int i = 0; i < NUM_FIREFLIES; i++) {

    Firefly &f = fireflies[i];

    if (!f.active) continue;

    if (f.transitionState == ENTERING ||
        f.transitionState == LEAVING) {

      bool finished = f.updateTransition();

      // An outgoing firefly has completely left.

      if (finished && f.transitionState == LEAVING) {

        // Send the departing firefly's color back to Processing.
        Serial.print("RETURN,");
        Serial.print(f.red);
        Serial.print(",");
        Serial.print(f.green);
        Serial.print(",");
        Serial.println(f.blue);

        f.active = false;
        f.transitionState = NORMAL;
      }

    } else {

      f.update(dt, dtMs);
    }

    // Draw only active fireflies.

    if (f.active) {
      drawFirefly(f);
    }
  }

  // Update and draw sparkles.

  for (int i = 0; i < MAX_SPARKLES; i++) {
    sparkles[i].update(dt);
    sparkles[i].display();
  }

  // Display completed frame.

  canvas.pushSprite(0, 0);

  // Finish a release batch once every firefly has exited.

  if (releaseInProgress &&
      queueNext >= queueCount &&
      activeFireflyCount() == 0) {

    releaseInProgress = false;

    Serial.println("RELEASE_DONE");
  }

  delay(16);
}
