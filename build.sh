#!/bin/bash

# stop on first error:
set -e

cd "$(dirname "$0")"

# prefer docker if present (on Podman Desktop `docker` is usually a podman shim), else podman:
if [ -n "$CONTAINER_CLI" ]; then
  CLI="$CONTAINER_CLI"
elif command -v docker >/dev/null 2>&1; then
  CLI=docker
elif command -v podman >/dev/null 2>&1; then
  CLI=podman
else
  echo "Neither docker nor podman found in PATH" >&2
  exit 1
fi

QINST=qinst-lite-linux-24.1std-1077.run
if [ ! -f "$QINST" ]; then
  echo "Missing $QINST" >&2
  echo "Altera blocks command-line downloads; download it with a browser into $(pwd):" >&2
  echo "  https://download.altera.com/akdlm/software/acdsinst/24.1std/1077/qinst/$QINST" >&2
  exit 1
fi

# clone sd2snes repo into sd2snes/ if that directory does not already exist:
if [ ! -d "sd2snes" ]; then
  echo Cloning sd2snes repository into sd2snes/
  git clone https://github.com/mrehkopf/sd2snes.git
else
  echo Existing working copy of sd2snes/ found.
fi

# build the image which compiles the sd2snes FPGA cores and firmware:
echo "Building image which compiles the sd2snes FPGA and firmware (using $CLI)"
$CLI build --platform linux/amd64 --build-arg FW_VERSION="${FW_VERSION}" -t sd2snes-fpga .

# create the container from the image to extract the build results:
echo Extracting build outputs
container_id=$($CLI create --platform linux/amd64 sd2snes-fpga)
trap '$CLI rm "$container_id" >/dev/null' EXIT
$CLI cp "${container_id}:/work/sd2snes/src/obj-mk3/firmware.im3" .
$CLI cp "${container_id}:/work/sd2snes/src/obj-mk3-stm32/firmware.stm" .
$CLI cp "${container_id}:/work/sd2snes/verilog/sd2snes_base/fpga_base.bi3" .
$CLI cp "${container_id}:/work/sd2snes/verilog/sd2snes_mini/fpga_mini.bi3" .

echo "Successfully built firmware.im3, firmware.stm, fpga_base.bi3 and fpga_mini.bi3 for MK3"
