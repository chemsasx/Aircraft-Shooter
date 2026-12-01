# Aircraft-Shooter

ECE241 course project (Team 200): a boss-fight shooter on the DE1-SoC FPGA,
written in Verilog, with a PS/2 mouse and 640x480 VGA output.

## How to play
- Start screen: space background, "AIRCRAFT SHOOTER" and "CLICK TO START", and the player (the mouse moves it). Left click starts the game.
- Game: the player fights the boss. When the player's HP or the boss's HP reaches 0, the game ends.
  - Left click: a burst of 3 bullets.
  - Hold the right button: a thin blue aim line goes up from the player (to the boss if it is in front, else to the top).
  - Hold the right button + left click: laser. It stays on the screen for 1 s, the boss loses 1 HP if it is in front, and the next laser is ready 5 s later.
- End screen: space background, "YOU WIN!" (boss HP = 0) or "YOU LOSE!" (player HP = 0), and "CLICK TO RESTART". Left click starts a new game.
- `KEY[0]`: reset (back to the start screen)
- Move the mouse to move the player (a 37 x 66 pixel-art ship). Left click fires a burst of 3 bullets (blue, like the engine flame).
- The boss (a 112 x 117 pixel-art ship) moves left and right at the top. Every 2 s it fires a burst of 3 aimed bullets (each one a 40 x 10 pair of red orbs).
- HP bars: boss at the top (red), player at the bottom (blue). Grey shows HP already lost.
- LEDs: `LEDR[3:1]` player bullets, `LEDR[6:4]` boss bullets, `LEDR[7]` laser ready, `LEDR[9:8]` scene (00 start, 01 game, 10 end).

## Modules
| File | Module(s) | What it does |
|---|---|---|
| `top.v` | top | All game constants. Connects every module. |
| `mouse_decoder.v`, `PS2/` | mouse_decoder | PS/2 mouse packets to dx, dy and clicks |
| `player.v` | player | Player position, clamped to the screen |
| `player_bullet.v` | player_bullet | 3-bullet burst going straight up |
| `boss.v` | boss | Moves left and right, fire timer |
| `boss_bullet.v` | boss_bullet | 3-bullet burst aimed at the player (Bresenham line) |
| `damage_detect.v` | damage_detect | Rectangle overlap tests; removes the bullet that hit; damage pulses |
| `hp_update.v` | hp_update | Player and boss HP counters |
| `laser.v` | laser | Aim line, laser (shown 1 s), 5 s cooldown, laser hit on the boss |
| `game_fsm.v` | game_fsm | Scene FSM: START_SCREEN -> GAME_SCREEN -> END_SCREEN -> GAME_SCREEN |
| `frame_tick.v` | frame_tick | 60 Hz frame pulse |
| `display.v`, `draw_rect.v` | display, draw_rect | Erase and redraw every object once per frame, then the HP bars |
| `image_rom.v` | image_rom | A ROM in on-chip memory, used three times by display (picture, text, background) |
| `MIF/pictures.hex` | - | Player 37 x 66, boss 112 x 117, boss bullet 40 x 10, 9-bit colours, `1c7` = transparent |
| `MIF/text.hex` | - | "CLICK TO START", "CLICK TO RESTART", "AIRCRAFT SHOOTER", "YOU WIN!", "YOU LOSE!" (35 rows high), 1 bit per pixel |
| `MIF/space_bg_160x120.hex` | - | Space background at 1/4 size; clearing and erasing paint it back |
| `MIF/space_bg_640_9.mif` | - | The same background at full size, loaded into the VGA memory when the FPGA is programmed |
| `vga/` | vga_adapter | Course VGA adapter |

## Why the background is stored at 1/4 size
The VGA frame buffer (640 x 480 x 9 bits) already uses most of the M10K memory on the
Cyclone V, so a second full-size copy of the background does not fit. A 160 x 120 copy
(about 20 M10K blocks) does; screen pixel (x, y) uses word (y/4) * 160 + (x/4).

## Build
Open `project_final.qpf` in Quartus, compile, and program the `.sof` to the DE1-SoC (5CSEMA5F31).

## Simulation (ModelSim)
In the `ModelSim/` folder, run `do sim_draw_rect.do`, `do sim_display.do`, `do sim_boss.do`,
`do sim_damage_hp.do`, `do sim_game_fsm.do` or `do sim_laser.do`. Each testbench lists its expected output at the top.
