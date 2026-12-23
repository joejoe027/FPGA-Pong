

Uploading pong_demo.mp4…

# FPGA Pong: VGA Game Processor in VHDL

A two player Pong style game on a Xilinx Spartan-3E FPGA, drawn on a 640 × 480 VGA monitor. The video timing, game logic and drawing are all done in VHDL, with no processor.

<p align="center">
  <a href="docs/pong_demo.mp4"><img src="docs/images/demo.webp" width="600" alt="The game running on a monitor"></a>
  <br>
  <a href="docs/pong_demo.mp4">Watch the full video</a>
</p>

## Highlights

- **Custom VGA controller:** a 25 MHz pixel clock, horizontal and vertical counters and sync pulses, all generated from the 50 MHz board clock.
- **Game logic in hardware:** a three state controller (serve, play, goal) with paddle movement, wall and paddle collisions and scoring through the side openings.
- **Verified on hardware** with ChipScope captures and on a real monitor.
- **Self-checking testbenches** that run in GHDL, without the board or ISE.

## On the board

<div align="center">

| Ball in play | Goal (ball turns red) |
|---|---|
| <img src="docs/images/play.jpg" width="380" alt="Ball in play"> | <img src="docs/images/goal.jpg" width="380" alt="Red ball passing through the left opening"> |

</div>

## Controls

<div align="center">

| Paddle | Move | Direction |
|---|---|---|
| Left (blue) | SW1 = 1 | SW0: 1 is up, 0 is down |
| Right (pink) | SW2 = 1 | SW3: 1 is up, 0 is down |

</div>

## How it works

- **Scan:** two counters track the current pixel and line, and produce the sync pulses and the visible area.
- **Game update:** a second counter moves the ball and paddles about every 6 ms, separately from the pixel rate.
- **Drawing:** for each visible pixel, the current position is compared with the borders, centre line, paddles and ball to pick the colour.

## ChipScope captures

End of a line, showing horizontal sync and the counter wrapping:

![Horizontal sync capture](docs/images/hsync.png)

Several lines in a row, with the vertical counter counting up:

![Vertical counter capture](docs/images/lines.png)

## Testbenches

Install [GHDL](https://github.com/ghdl/ghdl), then run:

```
sh sim/run.sh
```

It takes a few minutes.

- `game_tb` checks the serve, paddle controls, borders, bounces, scoring and restart. It uses a copy of the design with a faster game update so it can be simulated quickly. All checks pass.
- `vga_tb` checks the timing and picture of the unchanged design against the standard 640 × 480 values.

## Known limitation

The counters run one step longer than the standard, which `vga_tb` reports as failures. The monitor still displays the game.

<div align="center">

| Timing | Standard | This design |
|---|---|---|
| Clocks per line | 800 | 801 |
| Lines per frame | 525 | 526 |
| Visible lines | 480 | 478 |

</div>

## Repository layout

```
hdl/vga_controller.vhd   The whole design
Main.ucf                 Pin assignments
Pong.xise                ISE project
ipcore_dir/              ChipScope core settings
sim/                     Testbenches
docs/                    Report and images
```

## Running it on a board

1. Open `Pong.xise` in Xilinx ISE.
2. Regenerate the ChipScope cores (`ICON`, `ILA`) from `ipcore_dir/`.
3. Synthesize, implement and program a Spartan-3E Starter Kit with a VGA monitor connected.

The full write-up is in [docs/report.pdf](docs/report.pdf).
