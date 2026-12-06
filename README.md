# MARIO.ASM — 16-Bit x86 DOS Platformer

A faithful, bare-metal recreation of *Super Mario Bros.* written entirely in **16-bit 8086/x86 NASM assembly** for MS-DOS. Compiled down to a standalone `.COM` executable with zero external libraries, it interacts directly with VGA memory, the Programmable Interval Timer (PIT), and hardware interrupt controllers.

---

## ✨ Features

* **Pure 16-Bit Real-Mode Assembly:** Written for the Intel 8086 architecture (`cpu 8086`, `bits 16`), featuring custom macro expansions (`LJ`) to bypass the 8086 short conditional jump range limit ($\pm 127$ bytes).
* **VGA Mode 13h Graphics:** $320 \times 200$ 256-color graphics with a dynamically allocated 64,000-byte off-screen back buffer (`INT 21h / AH=48h`) for tear-free double-buffered rendering.
* **Custom Hardware Interrupts:**
  * **IRQ0 (`INT 08h`):** Reprograms PIT Channel 0 (`DIVISOR = 39773`) for a locked **30 FPS** game loop while chaining to the original BIOS timer interrupt so the system clock stays accurate.
  * **IRQ1 (`INT 09h`):** Custom keyboard handler supporting simultaneous multi-key tracking (`held` states) and single-frame edge detection (`pressed` states) without typematic repeat interference.
* **Fixed-Point Sub-Pixel Physics:** Uses **16.8 fixed-point** coordinates and **8.8 fixed-point** velocities for smooth acceleration, friction, variable jump height, and 4-frame jump input buffering.
* **Complete Gameplay Loop:**
  * Title menu, pause overlay, death/game-over sequences, and end-of-level flagpole slide & time-bonus tally.
  * Super Mushrooms, breakable bricks, `?` coin/item blocks, Goombas, and ledge-aware Koopas with kickable shells and combo stomp chains.
  * Custom $3 \times 5$ bitmap font renderer for the real-time HUD (Score, Coins, World, Time, Lives, and Health).

---

## 🎮 Controls

| Key | Action |
| :--- | :--- |
| **Left / Right Arrows** | Walk / Steer |
| **Left Shift** | Hold to Run (increases max horizontal speed) |
| **Spacebar** | Jump (tap for short hop, hold for high jump) |
| **Up / Down Arrows** | Navigate Title Menu |
| **Enter** | Select Menu Option / Dismiss Result Screen |
| **P** | Pause / Resume Gameplay |
| **Esc** | Return to Title / Quit from Title |

---

## 🛠️ Building & Running

### Prerequisites
* **[NASM](https://www.nasm.us/)** (Netwide Assembler)
* **[DOSBox](https://www.dosbox.com/)**, **DOSBox-X**, or a real 16-bit MS-DOS environment

### 1. Assemble the Binary
Assemble the source into a flat `.COM` executable:

```bash
nasm proj1.asm -f bin -o proj1.com -l proj1.lst
```

*(Note: If your source file is named `mario.asm`, adjust the input/output filenames accordingly.)*

### 2. Run in DOSBox
Mount your build directory inside DOSBox and execute the `.COM` binary:

```dos
mount c /path/to/your/build/folder
c:
proj1.com
```

---

## 🏗️ Technical Architecture

* **Memory Management:** On startup (`boot`), the program shrinks its DOS memory block (`INT 21h / AH=4Ah`) and allocates `4000` paragraphs ($64,000$ bytes) for the video back buffer, cleanly releasing it and restoring original IVT vectors on exit.
* **World & Tilemap:** The level spans `64 × 12` tiles ($1024 \times 192$ pixels) with smooth horizontal camera scrolling (`camera`). Tile collisions are resolved independently on the X and Y axes via AABB grid scanning (`scan`).
* **Sprite & Tile Blitter:** Includes a dedicated transparent sprite renderer (`sprite`) with horizontal mirroring support (`mirror`) and fast `REP MOVSW` copying for opaque $16 \times 16$ background tiles (`drawTile`).