# What is it?
This repository contains a `Dockerfile` which compiles the [sd2snes](https://github.com/mrehkopf/sd2snes)
FPGA cores and firmware for the **mk3** (FXPAK / FXPAK Pro) hardware:

| Output          | Source                                          | Notes                                       |
|-----------------|-------------------------------------------------|---------------------------------------------|
| `fpga_base.bi3` | `verilog/sd2snes_base` (Quartus Prime Lite 24.1) | copy to `/sd2snes/` on the SD card          |
| `fpga_mini.bi3` | `verilog/sd2snes_mini` (Quartus Prime Lite 24.1) | embedded into both firmware images          |
| `firmware.im3`  | `src`, `CONFIG=config-mk3` (LPC1756 MCU)          | copy to `/sd2snes/` on the SD card          |
| `firmware.stm`  | `src`, `CONFIG=config-mk3-stm32` (STM32F401 MCU)  | copy to `/sd2snes/` on the SD card          |

mk2 (Xilinx ISE 14.7) builds are not supported.

# Prerequisites
1. Docker or Podman. On Apple Silicon, the build runs as `linux/amd64` under Rosetta (see below).
1. About 25 GB of free disk space in the container VM (Quartus is large).
1. Download the Quartus Prime Lite installer **with a web browser** (Altera's CDN rejects command-line
   downloads) and put it in the root of this repository:
   <https://download.altera.com/akdlm/software/acdsinst/24.1std/1077/qinst/qinst-lite-linux-24.1std-1077.run>

   The image build extracts it and runs `qinst.sh --cli`, which downloads and installs only the
   `quartus` and `cyclone` components (about 2.6 GB of downloads).

# How to build
Run `./build.sh`. It clones `sd2snes/` if it is missing, builds the `sd2snes-fpga` image, and copies the
four output files listed above into the current directory. Set `CONTAINER_CLI=podman` to force Podman.

To get an interactive shell with all the tools but without building sd2snes:

    docker build --platform linux/amd64 --target build -t sd2snes-base .
    docker run --rm -it --platform linux/amd64 -v "$PWD/sd2snes:/work/sd2snes" sd2snes-base

(Inside it, copy `verilog-settings.mk` to `verilog/settings.mk` first.)

# Apple Silicon (Podman)
Quartus only runs on x86_64. Under qemu emulation it is extremely slow, so the Podman machine should use
the `applehv` provider with Rosetta enabled:

    podman machine init --cpus 8 --memory 12288 --disk-size 100 --rootful   # with provider = "applehv"
    podman machine ssh 'sudo touch /etc/containers/enable-rosetta && sudo systemctl start rosetta-activation'
    podman run --rm --platform linux/amd64 ubuntu:22.04 grep -m1 vendor_id /proc/cpuinfo   # VirtualApple

Rosetta does not implement the x87 `ffreep` instruction, which Quartus' bundled SQLite uses, so
`quartus_map` would crash with `Illegal Instruction`. `scripts/patch-ffreep.sh` rewrites those
instructions to the equivalent `fstp %st(0)` during the image build.

# How to run
1. This guide assumes that you have an existing firmware installation (v1.11.0) on your SD card,
   complete with all its `*.bi3` files in the `/sd2snes/` folder.
1. **MAKE A BACKUP OF YOUR EXISTING FIRMWARE FILES FROM YOUR SD CARD!!!**
1. Copy `firmware.im3` (or `firmware.stm` for STM32-based units) and `fpga_base.bi3` into the SD card's
   `/sd2snes/` folder.

![Demo](demo.jpg)

# Caveats
1. Only `fpga_base` and `fpga_mini` are compiled. The other cores (`cx4`, `gsu`, `sa1`, ...) can be built
   the same way (`make -C verilog/sd2snes_<core> mk3`) at the cost of a lot more build time.
1. The firmware and `fpga_base.bi3` are tightly coupled; build and deploy them together.
