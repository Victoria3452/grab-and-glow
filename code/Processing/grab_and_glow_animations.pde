import processing.serial.*;

Serial esp32;

String currentMode = "CATCH";

boolean simulatedLidOpen = false;
boolean interactionArmed = true;
boolean catchRequestPending = false;

color pendingCatchColor;

ArrayList<Firefly> fireflies = new ArrayList<Firefly>();
ArrayList<Sparkle> sparkles = new ArrayList<Sparkle>();

int numberOfFireflies = 45;

float farLevel = 0;
float targetFarLevel = 0;

float sharedPulsePhase = 0;
float sharedPulse = 0;

float sensorDistanceCm = -1;

// ------------------------------------
// RELEASE MODE SENSOR CONTROL
// ------------------------------------

boolean sensorReleaseTriggered = false;

// A reading above this means the lid has been lifted.
final float LID_OPEN_THRESHOLD = 100;

// Hand-tracking range.
final float HAND_NEAR_DISTANCE = 2;
final float HAND_FAR_DISTANCE = 40;

// ------------------------------------
// CATCH MODE LID DETECTION
// ------------------------------------

boolean sensorLidOpen = false;

int openReadings = 0;
int closedReadings = 0;

final int SENSOR_CONFIRM_READINGS = 3;

final float CATCH_OPEN_THRESHOLD = 100;
final float CATCH_CLOSED_THRESHOLD = 10;

// ------------------------------------
// FIREFLY TRANSITIONS
// ------------------------------------

final int NORMAL = 0;
final int LEAVING = 1;
final int ENTERING = 2;

final int TRANSITION_DURATION = 1800;

// ------------------------------------
// SPECIAL ANIMATION TIMER
// ------------------------------------

final int SPECIAL_INTERVAL = 60000; // 1 minute
final int GATHER_DURATION = 3000;
final int SWIRL_DURATION = 4000;
final int SCATTER_DURATION = 2000;

final float SPECIAL_MIN_RANGE = 0.35;
final float SPECIAL_MAX_RANGE = 0.70;

final int SPECIAL_DURATION =
  GATHER_DURATION + SWIRL_DURATION + SCATTER_DURATION;

int nextSpecialTime;
int specialStartTime = 0;

boolean specialAnimationActive = false;


// ------------------------------------
// SETUP
// ------------------------------------

void setup() {
  fullScreen();
  smooth(4);

  for (int i = 0; i < numberOfFireflies; i++) {
    fireflies.add(new Firefly());
  }

  nextSpecialTime = millis() + SPECIAL_INTERVAL;
  
  // Show available serial ports in the console.
  println(Serial.list());

  // Change COM5 to the TTGO's actual port.
  esp32 = new Serial(this, "COM10", 115200);
  esp32.bufferUntil('\n');
  
  esp32.write("STATUS\n");
}


// ------------------------------------
// MAIN DRAW LOOP
// ------------------------------------

void draw() {

  background(8, 24, 33);

  //// Mouse position simulates sensor distance.
  //// Top = close, bottom = far away.

  //targetFarLevel = constrain(
  //  map(mouseY, 80, height - 80, 0, 1),
  //  0, 1
  //);

  //farLevel = lerp(farLevel, targetFarLevel, 0.15);
  
  // ------------------------------------
// SENSOR CONTROLS ANIMATIONS
// ------------------------------------

  if (currentMode.equals("RELEASE")) {
  
    // Check whether the lid has been lifted.
    if (sensorDistanceCm >= LID_OPEN_THRESHOLD &&
        !sensorReleaseTriggered) {
  
      println("LID OPEN: Starting release.");
  
      // Release all captured fireflies on the TTGO.
      esp32.write("RELEASE\n");
  
      sensorReleaseTriggered = true;
    }
  
    // Map hand distance to the existing animation controls.
    if (sensorDistanceCm >= 0) {
  
      targetFarLevel = constrain(
        map(
          sensorDistanceCm,
          HAND_NEAR_DISTANCE,
          HAND_FAR_DISTANCE,
          0, 1
        ),
        0, 1
      );
    }
  
  } else {
  
    // Keep the mouse simulation available in CATCH mode.
    targetFarLevel = constrain(
      map(mouseY, 80, height - 80, 0, 1),
      0, 1
    );
  }
  
  // Smooth out changes in sensor readings.
  farLevel = lerp(farLevel, targetFarLevel, 0.15);

  // Shared pulse controls synchronization.

  sharedPulsePhase += 0.045;
  sharedPulse = (sin(sharedPulsePhase) + 1) / 2;


  // --------------------------------
  // CHECK SPECIAL ANIMATION TIMER
  // --------------------------------

  if (!specialAnimationActive &&
      millis() >= nextSpecialTime &&
      farLevel >= SPECIAL_MIN_RANGE &&
      farLevel <= SPECIAL_MAX_RANGE) {

    startSpecialAnimation();

    nextSpecialTime = millis() + SPECIAL_INTERVAL;
  }


  int specialElapsed = 0;

  if (specialAnimationActive) {

    specialElapsed = millis() - specialStartTime;

    if (specialElapsed >= SPECIAL_DURATION) {
      endSpecialAnimation();
    }
  }


  // --------------------------------
  // UPDATE AND DRAW FIREFLIES
  // --------------------------------

  // Loop backwards so fireflies can safely be removed.

  for (int i = fireflies.size() - 1; i >= 0; i--) {

    Firefly f = fireflies.get(i);

    // Transitioning fireflies temporarily ignore
    // normal wandering and special animation movement.

    if (f.transitionState == LEAVING ||
        f.transitionState == ENTERING) {

      boolean finished = f.updateTransition();

      // Remove a firefly after it completely exits.
      
      if (finished && f.transitionState == LEAVING) {

        fireflies.remove(i);

        // Tell the TTGO to add one firefly.
        if (catchRequestPending) {

          int r = int(red(pendingCatchColor));
          int g = int(green(pendingCatchColor));
          int b = int(blue(pendingCatchColor));
        
          // Send the command and all three color values.
          esp32.write("CATCH," + r + "," + g + "," + b + "\n");
        
          catchRequestPending = false;
        
          println("Firefly sent to TTGO with color: "
            + r + ", " + g + ", " + b);
        }

        continue;
      }

    } else {

      if (specialAnimationActive) {
        f.updateSpecial(specialElapsed);
      } else {
        f.update();
      }
    }

    f.display();
  }


  // --------------------------------
  // SPARKLES
  // --------------------------------

  for (int i = sparkles.size() - 1; i >= 0; i--) {

    Sparkle s = sparkles.get(i);

    s.update();
    s.display();

    if (s.isDead()) {
      sparkles.remove(i);
    }
  }


  //drawInstructions();
}

void mousePressed() {
  
  //Physical lid interactions are controlled by the sensor
  
  //// RELEASE mode is controlled by the distance sensor.
  //if (currentMode.equals("RELEASE")) {
  //  return;
  //}

  //// Toggle the simulated jar lid.
  //simulatedLidOpen = !simulatedLidOpen;

  //if (simulatedLidOpen) {

  //  println("JAR OPEN");

  //  // Only allow one interaction per open/close cycle.
  //  if (interactionArmed) {

  //    interactionArmed = false;

  //    if (currentMode.equals("CATCH")) {

  //      println("CATCH: Sending one firefly.");

  //      startOneLeaving();

  //    } else if (currentMode.equals("RELEASE")) {

  //      println("RELEASE: Sending release command.");

  //      esp32.write("RELEASE\n");
  //    }
  //  }

  //} else {

  //  println("JAR CLOSED");

  //  // Closing the jar allows another interaction.
  //  interactionArmed = true;
  //}
}

void serialEvent(Serial port) {

  String message = port.readStringUntil('\n');

  if (message == null) return;

  message = trim(message);

  println("ESP32: " + message);
  
  if (message.startsWith("DIST,")) {
  
    String[] values = split(message, ',');
  
    if (values.length == 2) {
  
      sensorDistanceCm = float(values[1]);
  
      println("Sensor distance: " + sensorDistanceCm + " cm");
  
      // Check the lid state using the sensor.
      handleSensorLidState(sensorDistanceCm);
    }
  }

  if (message.equals("MODE,CATCH")) {

    currentMode = "CATCH";
    sensorReleaseTriggered = false;
    interactionArmed = !simulatedLidOpen;

    println("Mode changed to CATCH.");

  } else if (message.equals("MODE,RELEASE")) {

    currentMode = "RELEASE";
    sensorReleaseTriggered = false;
    interactionArmed = !simulatedLidOpen;

    println("Mode changed to RELEASE.");

  } else if (message.startsWith("RETURN,")) {

    String[] values = split(message, ',');
  
    if (values.length == 4) {
  
      int r = int(values[1]);
      int g = int(values[2]);
      int b = int(values[3]);
  
      addReturningFirefly(color(r, g, b));
    }

  } else if (message.equals("RELEASE_DONE")) {

    println("All fireflies have returned.");
  }
}

// ------------------------------------
// SENSOR LID DETECTION
// ------------------------------------

void handleSensorLidState(float distance) {

  // --------------------------------
  // LID OPEN
  // --------------------------------

  if (distance >= CATCH_OPEN_THRESHOLD) {

    openReadings++;
    closedReadings = 0;

    // Confirm the lid is open.
    if (openReadings >= SENSOR_CONFIRM_READINGS &&
        !sensorLidOpen) {

      sensorLidOpen = true;

      println("SENSOR: LID OPEN");

      // CATCH MODE: Send exactly one firefly.
      if (currentMode.equals("CATCH")) {

        println("CATCH: Sending one firefly.");

        startOneLeaving();
      }
    }
  }

  // --------------------------------
  // LID CLOSED
  // --------------------------------

  else if (distance <= CATCH_CLOSED_THRESHOLD) {

    closedReadings++;
    openReadings = 0;

    // Confirm the lid is closed.
    if (closedReadings >= SENSOR_CONFIRM_READINGS &&
        sensorLidOpen) {

      sensorLidOpen = false;

      println("SENSOR: LID CLOSED");
      println("CATCH: Ready for next interaction.");
    }
  }

  // --------------------------------
  // INTERMEDIATE DISTANCE
  // --------------------------------

  else {

    // Don't change the current lid state.
    openReadings = 0;
    closedReadings = 0;
  }
}

boolean startOneLeaving() {

  if (catchRequestPending) return false;

  for (Firefly f : fireflies) {

    if (f.transitionState == NORMAL) {

      // Save this firefly's color before it leaves.
      pendingCatchColor = f.fireflyColor;

      f.startLeaving();
      catchRequestPending = true;

      println("Sending color: "
        + int(red(pendingCatchColor)) + ", "
        + int(green(pendingCatchColor)) + ", "
        + int(blue(pendingCatchColor)));

      return true;
    }
  }

  println("No fireflies available to catch.");
  return false;
}


void addReturningFirefly(color incomingColor) {

  Firefly f = new Firefly();

  // Give the new firefly the exact color received from TTGO.
  f.fireflyColor = incomingColor;

  f.startEntering();
  fireflies.add(f);

  println("Firefly returned with color: "
    + int(red(incomingColor)) + ", "
    + int(green(incomingColor)) + ", "
    + int(blue(incomingColor)));
}

// ------------------------------------
// KEYBOARD CONTROLS
// ------------------------------------

void keyPressed() {

  // C = Send one firefly off screen.

  if (key == 'c' || key == 'C') {

    for (Firefly f : fireflies) {

      if (f.transitionState == NORMAL) {

        f.startLeaving();
        break;
      }
    }
  }


  // R = Bring one firefly into the swarm.

  if (key == 'r' || key == 'R') {

    Firefly f = new Firefly();

    f.startEntering();

    fireflies.add(f);
  }
}


// ------------------------------------
// START / END SPECIAL ANIMATION
// ------------------------------------

void startSpecialAnimation() {

  specialAnimationActive = true;
  specialStartTime = millis();

  for (Firefly f : fireflies) {
    if (f.transitionState == NORMAL) {
      f.startSpecial();
    }
  }
}


void endSpecialAnimation() {

  specialAnimationActive = false;

  for (Firefly f : fireflies) {
    if (f.transitionState == NORMAL) {
      f.endSpecial();
    }
  }
}


// ------------------------------------
// FIREFLY CLASS
// ------------------------------------

class Firefly {

  float x, y;
  float vx, vy;

  float direction;
  float phase;
  float pulseSpeed;
  float wingPhase;

  float glowSize;

  color fireflyColor;

  float flashCooldown;
  float flashDuration = 0;

  // Special animation properties.

  float specialAngle;
  float orbitRadius;
  float scatterAngle;

  float gatherX;
  float gatherY;

  float scatterStartX;
  float scatterStartY;

  // Transition properties.

  int transitionState = NORMAL;

  float startX, startY;
  float targetX, targetY;

  int transitionStartTime;


  // --------------------------------
  // CONSTRUCTOR
  // --------------------------------

  Firefly() {

    x = random(width);
    y = random(height);

    vx = random(-0.8, 0.8);
    vy = random(-0.5, 0.5);

    direction = random(TWO_PI);

    phase = random(TWO_PI);
    pulseSpeed = random(0.035, 0.075);
    wingPhase = random(TWO_PI);

    glowSize = random(12, 20);

    // Three possible firefly colors.

    float choice = random(1);

    if (choice < 0.70) {
      fireflyColor = color(220, 245, 75);
    } else if (choice < 0.90) {
      fireflyColor = color(70, 255, 100);
    } else {
      fireflyColor = color(65, 175, 255);
    }

    flashCooldown = random(60, 300);
  }


  // --------------------------------
  // START LEAVING SCREEN
  // --------------------------------

  void startLeaving() {

    transitionState = LEAVING;

    startX = x;
    startY = y;

    // Firefly travels beyond the right edge.

    targetX = width + 60;

    // Add a little vertical variation to its path.

    targetY = constrain(
      y + random(-120, 120),
      20,
      height - 20
    );

    transitionStartTime = millis();
  }


  // --------------------------------
  // START ENTERING SCREEN
  // --------------------------------

  void startEntering() {

    transitionState = ENTERING;

    // Start outside the right edge.

    x = width + 60;
    y = random(height * 0.15, height * 0.85);

    startX = x;
    startY = y;

    // Choose a destination inside the swarm.

    targetX = random(width * 0.20, width * 0.75);
    targetY = random(height * 0.15, height * 0.85);

    transitionStartTime = millis();
  }


  // --------------------------------
  // UPDATE TRANSITION
  // --------------------------------

  boolean updateTransition() {

    float progress =
      (millis() - transitionStartTime) /
      float(TRANSITION_DURATION);

    progress = constrain(progress, 0, 1);

    // Smooth easing.

    float eased = smoothStep(0, 1, progress);

    float previousX = x;
    float previousY = y;

    x = lerp(startX, targetX, eased);
    y = lerp(startY, targetY, eased);

    // Update velocity so the firefly faces
    // the direction in which it is traveling.

    vx = x - previousX;
    vy = y - previousY;

    // Keep its wings moving during the transition.

    phase += pulseSpeed;
    wingPhase += 0.16;

    // When an entering firefly reaches its destination,
    // return it to normal wandering.

    if (progress >= 1) {

      if (transitionState == ENTERING) {

        transitionState = NORMAL;

        vx = random(-0.8, 0.8);
        vy = random(-0.5, 0.5);

        direction = random(TWO_PI);
      }

      return true;
    }

    return false;
  }


  // --------------------------------
  // NORMAL MOVEMENT
  // --------------------------------

  void update() {

    float movementSpeed = lerp(0.5, 2.8, farLevel);

    direction += random(-0.12, 0.12) * movementSpeed;

    vx += cos(direction) * 0.035 * movementSpeed;
    vy += sin(direction) * 0.035 * movementSpeed;

    vx *= 0.995;
    vy *= 0.995;

    float speed = sqrt(vx * vx + vy * vy);
    float maxSpeed = lerp(0.8, 3.5, farLevel);

    if (speed > maxSpeed) {
      vx = (vx / speed) * maxSpeed;
      vy = (vy / speed) * maxSpeed;
    }

    x += vx;
    y += vy;

    // Wrap around screen edges.

    if (x < -20) x = width + 20;
    if (x > width + 20) x = -20;

    if (y < -20) y = height + 20;
    if (y > height + 20) y = -20;

    phase += pulseSpeed;
    wingPhase += 0.16;

    // Flash timing.

    if (flashCooldown > 0) {
      flashCooldown--;
    }

    if (flashCooldown <= 0) {

      flashDuration = random(10, 18);

      float nextCooldown = lerp(
        random(240, 420),
        random(45, 100),
        farLevel
      );

      flashCooldown = nextCooldown;

      // Emit sparkles when sufficiently far away.

      if (farLevel > 0.55) {

        int sparkleCount = int(lerp(1, 5, farLevel));

        for (int i = 0; i < sparkleCount; i++) {

          sparkles.add(
            new Sparkle(x, y, fireflyColor)
          );
        }
      }
    }

    if (flashDuration > 0) {
      flashDuration--;
    }
  }


  // --------------------------------
  // SPECIAL ANIMATION SETUP
  // --------------------------------

  void startSpecial() {

    specialAngle = random(TWO_PI);

    orbitRadius = random(
      35,
      min(width, height) * 0.35
    );

    gatherX = width / 2 + cos(specialAngle) * orbitRadius;
    gatherY = height / 2 + sin(specialAngle) * orbitRadius;

    scatterAngle = specialAngle;
  }


  // --------------------------------
  // GATHER / SWIRL / SCATTER
  // --------------------------------

  void updateSpecial(int elapsed) {

    phase += pulseSpeed;
    wingPhase += 0.16;

    sharedPulsePhase += 0.005;

    if (elapsed < GATHER_DURATION) {

      // STAGE 1: GATHER

      float progress = elapsed / float(GATHER_DURATION);

      float easedProgress = smoothStep(0, 1, progress);

      x = lerp(x, gatherX, 0.055 + easedProgress * 0.025);
      y = lerp(y, gatherY, 0.055 + easedProgress * 0.025);

    } else if (elapsed < GATHER_DURATION + SWIRL_DURATION) {

      // STAGE 2: SWIRL

      float swirlElapsed =
        (elapsed - GATHER_DURATION) / 1000.0;

      float angle = specialAngle + swirlElapsed * 1.7;

      float centerX = width / 2;
      float centerY = height / 2;

      x = centerX + cos(angle) * orbitRadius;
      y = centerY + sin(angle) * orbitRadius;

    } else {

      // STAGE 3: SCATTER

      float scatterElapsed =
        (elapsed - GATHER_DURATION - SWIRL_DURATION)
        / float(SCATTER_DURATION);

      float easedProgress = smoothStep(0, 1, scatterElapsed);

      float swirlAngle =
        specialAngle + SWIRL_DURATION / 1000.0 * 1.7;

      float startX = width / 2 +
        cos(swirlAngle) * orbitRadius;

      float startY = height / 2 +
        sin(swirlAngle) * orbitRadius;

      float scatterDistance = max(width, height) * 0.8;

      x = startX + cos(scatterAngle) *
        scatterDistance * easedProgress;

      y = startY + sin(scatterAngle) *
        scatterDistance * easedProgress;
    }
  }


  void endSpecial() {

    vx = cos(scatterAngle) * random(1.5, 3.0);
    vy = sin(scatterAngle) * random(1.5, 3.0);

    direction = scatterAngle;
  }


  // --------------------------------
  // DRAW FIREFLY
  // --------------------------------

  void display() {

    float individualPulse = (sin(phase) + 1) / 2;

    float syncAmount = smoothStep(
      0.12, 0.80, farLevel
    ) * 0.90;

    if (specialAnimationActive) {
      syncAmount = max(syncAmount, 0.95);
    }

    float lightPulse = lerp(
      individualPulse,
      sharedPulse,
      syncAmount
    );

    float baseBrightness = lerp(
      0.10, 0.48, farLevel
    );

    float pulseBrightness = lerp(
      0.10, 0.35, farLevel
    );

    if (specialAnimationActive) {
      baseBrightness = 0.55;
      pulseBrightness = 0.40;
    }

    float flashBoost = 0;

    if (flashDuration > 0) {

      flashBoost = map(
        flashDuration, 0, 18, 0, 0.65
      );
    }

    float brightness = constrain(
      baseBrightness +
      lightPulse * pulseBrightness +
      flashBoost,
      0, 1
    );

    float angle = atan2(vy, vx);

    if (specialAnimationActive &&
        transitionState == NORMAL) {

      angle = atan2(
        y - height / 2,
        x - width / 2
      );
    }

    pushMatrix();

    translate(x, y);
    rotate(angle);

    drawGlow(brightness);
    drawWings();
    drawBody();
    drawAntennae();

    popMatrix();
  }


  // --------------------------------
  // GLOW
  // --------------------------------

  void drawGlow(float brightness) {

    noStroke();

    for (int i = 18; i >= 1; i--) {

      float t = i / 18.0;

      float radius = glowSize * (1.0 + t * 2.5);

      float alpha = brightness * 22 *
        pow(1 - t, 2);

      fill(
        red(fireflyColor),
        green(fireflyColor),
        blue(fireflyColor),
        alpha
      );

      ellipse(-8, 0, radius, radius);
    }

    // Inner glow.

    fill(
      red(fireflyColor),
      green(fireflyColor),
      blue(fireflyColor),
      brightness * 85
    );

    ellipse(-8, 0, glowSize * 1.5, glowSize * 1.5);

    // Bright center.

    fill(
      red(fireflyColor),
      green(fireflyColor),
      blue(fireflyColor),
      brightness * 190
    );

    ellipse(-8, 0, 5, 5);
  }


  // --------------------------------
  // WINGS
  // --------------------------------

  void drawWings() {

    color wingColor = color(12, 29, 31);

    noStroke();
    fill(wingColor);

    for (int pair = 0; pair < 3; pair++) {

      float flutter =
        sin(wingPhase + pair * 1.1) * 0.13;

      float wingX = -2 - pair * 3.0;

      pushMatrix();
      translate(wingX, 0);

      // Upper wing.

      pushMatrix();
      rotate(-0.55 - flutter);
      ellipse(-2, -5, 10, 16);
      popMatrix();

      // Lower wing.

      pushMatrix();
      rotate(0.55 + flutter);
      ellipse(-2, 5, 10, 16);
      popMatrix();

      popMatrix();
    }
  }


  // --------------------------------
  // BODY
  // --------------------------------

  void drawBody() {

    noStroke();

    fill(5, 13, 18);

    ellipse(-8, 0, 15, 6);
    ellipse(0, 0, 9, 7);
    ellipse(6, 0, 7, 7);

    fill(35, 45, 40);

    ellipse(7, -2, 1.5, 1.5);
    ellipse(7, 2, 1.5, 1.5);
  }


  // --------------------------------
  // ANTENNAE
  // --------------------------------

  void drawAntennae() {

    noFill();

    stroke(15, 25, 27);
    strokeWeight(1);

    bezier(
      7, -2,
      10, -7,
      14, -8,
      17, -6
    );

    bezier(
      7, 2,
      10, 7,
      14, 8,
      17, 6
    );
  }
}


// ------------------------------------
// SPARKLE PARTICLES
// ------------------------------------

class Sparkle {

  float x, y;
  float vx, vy;

  float life;
  float maxLife;

  float sparkleSize;

  color sparkleColor;


  Sparkle(float startX, float startY, color c) {

    x = startX + random(-5, 5);
    y = startY + random(-5, 5);

    float angle = random(TWO_PI);
    float speed = random(0.3, 1.8);

    vx = cos(angle) * speed;
    vy = sin(angle) * speed;

    maxLife = random(25, 55);
    life = maxLife;

    sparkleSize = random(1.5, 3.5);

    sparkleColor = c;
  }


  void update() {

    x += vx;
    y += vy;

    vx *= 0.97;
    vy *= 0.97;

    life--;
  }


  void display() {

    float alpha = map(
      life, 0, maxLife, 0, 180
    );

    noStroke();

    fill(
      red(sparkleColor),
      green(sparkleColor),
      blue(sparkleColor),
      alpha
    );

    ellipse(x, y, sparkleSize, sparkleSize);

    // Cross-shaped glimmer.

    stroke(
      red(sparkleColor),
      green(sparkleColor),
      blue(sparkleColor),
      alpha * 0.6
    );

    strokeWeight(0.7);

    line(
      x - sparkleSize * 1.5, y,
      x + sparkleSize * 1.5, y
    );

    line(
      x, y - sparkleSize * 1.5,
      x, y + sparkleSize * 1.5
    );
  }


  boolean isDead() {
    return life <= 0;
  }
}


// ------------------------------------
// DISTANCE / INSTRUCTIONS
// ------------------------------------

float smoothStep(float edge0, float edge1, float value) {

  float t = constrain(
    (value - edge0) / (edge1 - edge0),
    0, 1
  );

  return t * t * (3 - 2 * t);
}


void drawInstructions() {

  fill(180, 195, 190);
  textSize(13);
  textAlign(LEFT);

  text(
    "MOVE MOUSE UP / DOWN TO SIMULATE DISTANCE",
    20, 25
  );

  String behavior;

  if (farLevel < 0.30) {
    behavior = "CLOSE - DIM LIGHT";
  } else if (farLevel < 0.72) {
    behavior = "MEDIUM - SYNCHRONIZING";
  } else {
    behavior = "FAR - FLASHING + SPARKLES";
  }

  text(behavior, 20, 48);

  text(
    "DISTANCE LEVEL: " + int(farLevel * 100) + "%",
    20, 70
  );

  text(
    "SPARKLES: " + sparkles.size(),
    20, 92
  );


  // --------------------------------
  // TRANSITION CONTROLS / COUNT
  // --------------------------------

  text(
    "FIREFLIES: " + fireflies.size(),
    20, 114
  );

  text(
    "CLICK TO OPEN / CLOSE JAR",
    20, 136
  );


  // --------------------------------
  // SPECIAL EVENT STATUS
  // --------------------------------

  textAlign(RIGHT);

  if (specialAnimationActive) {

    int elapsed = millis() - specialStartTime;

    String stage;

    if (elapsed < GATHER_DURATION) {
      stage = "GATHERING";
    } else if (elapsed < GATHER_DURATION + SWIRL_DURATION) {
      stage = "SWIRLING";
    } else {
      stage = "SCATTERING";
    }

    fill(220, 245, 75);

    text(
      "SPECIAL EVENT: " + stage,
      width - 20, 25
    );

  } else {

    int remaining = max(
      0,
      (nextSpecialTime - millis()) / 1000
    );

    fill(180, 195, 190);

    text(
      "NEXT SPECIAL EVENT: " + remaining + "s",
      width - 20, 25
    );
  }

  textAlign(LEFT);
}
