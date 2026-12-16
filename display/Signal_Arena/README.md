# Signal Arena

Signal Arena is an FPGA tank game for the Terasic DE1-SoC. Clear three waves of a patrolling sentry and a pursuing hunter. Walls block tanks and shots. Destroy an opponent for 10 points and clear a wave for 5 more. You start with three shields and recover one between waves, up to four. The VGA display shows your score, shields, and wave.

## Controls

| Action | PS/2 keyboard | DE1-SoC controls |
| --- | --- | --- |
| Start or retry | Enter | KEY1 |
| Move and aim | Arrow keys or WASD | Hold KEY3 and select a direction with SW1 and SW0 |
| Fire in the last direction | Space | KEY2 |
| Reset | | KEY0 |

The board switch settings are `00` up, `01` right, `10` down, and `11` left.

## Build and play

Open [signal_arena.qpf](signal_arena.qpf) in Quartus Prime with Cyclone V device support. Compile the project in Quartus or run `quartus_sh --flow compile signal_arena` from this directory.

Connect a VGA display and program `output_files/signal_arena.sof` through USB-Blaster. A PS/2 keyboard is optional. Press KEY1 or Enter to start. The project drives 640 × 480 VGA using the board’s 50 MHz clock. [DE1-SoC board manual](https://www-ug.eecg.toronto.edu/desl/manuals/DE1-SoC_User_manual.pdf)
