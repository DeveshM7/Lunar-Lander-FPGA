# Lunar Lander — FPGA / SystemVerilog

A lunar-lander game implemented entirely in synthesizable **SystemVerilog** — no CPU and no software, just digital logic running on an FPGA lab board. The player burns fuel to control a descent, entering thrust values on the board's keypad and monitoring altitude, velocity, fuel, and thrust on the seven-segment displays. Touch down slowly enough and the **green LED** lights (safe landing); hit the surface too fast and the **red LED** lights (crash).

All quantities are kept in **binary-coded decimal (BCD)** so state values map directly onto the seven-segment displays.

## Gameplay

- **Numeric keys** set the thrust applied on each game tick.
- **Mode keys** switch the displayed value between Altitude, Velocity, Fuel, and Thrust.
- Each tick the lander integrates its physics; when it reaches the ground the design decides **land vs. crash** based on the descent velocity.

Initial conditions (parameterized): fuel `0x800`, altitude `0x4500`, velocity `0`, thrust `5`, gravity `5`.

## Design

The design is a clean datapath + control + I/O hierarchy (`top` → `lunarlander` → submodules):

| Module | Role |
|---|---|
| `top` | Board I/O wrapper (100 Hz clock, 20 pushbuttons, eight 7-seg displays, RGB LED). |
| `lunarlander` | Top-level game; wires the datapath, control, and display together. |
| `clock_psc` | Clock prescaler — divides 100 Hz down to a playable game-tick rate. |
| `keysync` | Synchronizes/encodes the keypad and generates a key-press strobe. |
| `ll_memory` | State registers for altitude, velocity, fuel, and thrust. |
| `ll_alu` | Physics engine: `alt' = alt + vel`, `vel' = vel − gravity + thrust` (thrust gated on remaining fuel), `fuel' = fuel − thrust`, with clamping at ground/empty. |
| `ll_control` | Game logic: detects ground contact, decides land vs. crash, gates state updates. |
| `ll_display` | Selects the displayed value by mode, draws labels, blanks leading zeros, shows signed velocity, drives crash/land LEDs. |

### BCD arithmetic stack

Built bottom-up:

`fa` (1-bit full adder) → `fa4` (4-bit) → `bcdadd1` (1-digit BCD add with +6 overflow correction) → `bcdadd4` (4-digit ripple adder) → `bcdaddsub4` (add/subtract via nine's-complement `bcd9comp1` and carry-in for ten's-complement subtraction).

`ssdec` decodes a hex nibble to seven-segment output with a blanking enable.

## Files

- `top.sv` — complete design (all modules).

## Target

Written for an FPGA digital-design lab board (100 Hz reference clock, pushbutton keypad, eight seven-segment displays, and an RGB status LED).
