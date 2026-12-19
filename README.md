# grab-and-glow

## About
**Grab & Glow** is an interactive installation that connects a physical firefly jar with a digital firefly swarm. Using an HC-SR04 ultrasonic distance sensor and an ESP32 TTGO T-Display, users can catch glowing fireflies one at a time and release them back into the digital environment. Processing handles the firefly animations, while serial communication synchronizes their movement between the jar and computer screen. The jar was designed to securely fit the components and the lid is silver and hinged to resemble a mason jar.

**[Blog Post](https://victoria3452.github.io/grab-and-glow.html)**

---

## Demo
<table>
  <tr>
    <td align="center">
      <img src="media/Catch and release.gif"
           alt="Catch and Release"
           width="400">
    </td>
    <td align="center">
      <img src="media/Release mode.gif"
           alt="Release Mode"
           width="400">
    </td>
  </tr>
  <tr>
    <td align="center">
       <img src="media/jar-closeup.gif"
           alt="Jar Closeup"
           width="400">
    </td>
    <td align="center">
      <img src="media/firefly-animation.gif"
           alt="Firefly animation"
           width="400">
    </td>
  </tr>
</table>

[Video of full experience](https://youtu.be/7Q6mxw2_M1M?is=uWi4Zxbbbr0DpouR)

## Design Goals
- Create intuitive physical interactions for catching and releasing fireflies
- Create seamless transitions between physical and digital environments
- Preserve individual firefly identities as they move between the physical jar and computer screen
- Use distance sensing to control firefly animations and respond to the user's movements
- Create visually engaging interactions through glowing colors, movement, and animated transitions
- Build upon existing firefly animations from the Chasing Fireflies project
- Create a convincing sense of fireflies inhabiting the physical jar
- Diffuse the ESP32 display's light to create a softer glow
- Design a hinged, silver-painted lid to resemble a traditional mason jar

---

## Installation & Reproduction

### Hardware
- ESP32 TTGO T-Display
- HC-SR04 Ultrasonic Distance Sensor
- USB-C cable
- Computer running Arduino IDE
- 4x Female / Female wires

### Software
- Arduino IDE
- Processing IDE

### Running the Project
1) **Print and Assemble the STL files** Optionally paint pieces
2) **Optionally Laser cut a 26cm x 17cm piece of frosted acrylic** Hot glue to cover the ESP32 opening in the jar.
3) **Wire the hardware** Connect the ESP32 and HC-SR04 with wires. GND to GND. 25 to Trig. 26 to Echo. 3V to VCC. 

<p>
  <img src="media/grab-and-glow-fritzing.png" alt="fritzing diagram" width="300">
</p>

3) **Upload the sketch to ESP32 in Arduino IDE** 
4) **Put the HC-SR04 and ESP32 inside the jar** Disconnect the USB-C cable before and after for easier placement.
5) **Run the Processing Script**
6) **Catch & Release** Use the L button to switch to Catch Mode and R button for Release Mode. In catch mode, open and close the lid to catch fireflies. In release mode, after opening the lid, move your hand over the distance sensor to affect the firefly animations.
