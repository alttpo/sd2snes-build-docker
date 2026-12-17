# Builds the sd2snes mk3 FPGA images (Cyclone IV E, via Quartus Prime Lite 24.1std)
# and the mk3 firmware images for both the LPC1756 (config-mk3) and STM32F401
# (config-mk3-stm32) MCU variants.
#
# Quartus only exists for x86_64 Linux, so the whole build runs as linux/amd64.
# On Apple Silicon, make sure the container VM uses Rosetta (see README.md).

ARG QUARTUS_VERSION=24.1std
ARG QUARTUS_BUILD=1077
ARG QUARTUS_DIR=/opt/altera_lite/${QUARTUS_VERSION}

######################################################
# Stage 1: install Quartus Prime Lite

FROM --platform=linux/amd64 ubuntu:22.04 AS quartus

ARG QUARTUS_VERSION
ARG QUARTUS_BUILD
ARG QUARTUS_DIR

ENV DEBIAN_FRONTEND=noninteractive LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
RUN apt-get update && \
	apt-get install -y --no-install-recommends ca-certificates locales libglib2.0-0 libfontconfig1 && \
	locale-gen en_US.UTF-8 && \
	rm -rf /var/lib/apt/lists/*

# Altera's CDN refuses non-browser downloads, so the installer must be downloaded
# manually with a browser into this directory first:
# https://download.altera.com/akdlm/software/acdsinst/24.1std/1077/qinst/qinst-lite-linux-24.1std-1077.run
COPY qinst-lite-linux-${QUARTUS_VERSION}-${QUARTUS_BUILD}.run /tmp/qinst.run

# extract the installer, then let qinst download and install only what is needed:
# the Quartus core plus Cyclone IV device support (sd2snes mk3 uses an EP4CE).
RUN sh /tmp/qinst.run --target /tmp/qinst --noexec && \
	/tmp/qinst/qinst.sh --cli --accept-eula \
		--download-dir /tmp/qdl \
		--install-dir ${QUARTUS_DIR} \
		--components quartus,cyclone \
		--delete-downloads && \
	rm -rf /tmp/qinst /tmp/qdl /tmp/qinst.run && \
	rm -rf ${QUARTUS_DIR}/nios2eds ${QUARTUS_DIR}/niosv && \
	test -x ${QUARTUS_DIR}/quartus/bin/quartus_map

# make Quartus runnable under Rosetta 2 (Apple Silicon); no-op in effect on real x86_64:
COPY scripts/patch-ffreep.sh /usr/local/bin/patch-ffreep.sh
RUN apt-get update && apt-get install -y --no-install-recommends binutils xxd && \
	patch-ffreep.sh \
	${QUARTUS_DIR}/quartus/linux64/libccl_sqlite3.so \
	${QUARTUS_DIR}/quartus/linux64/libsynth_vrfx2.so

######################################################
# Stage 1b: build exomizer (packs the firmware's embedded FPGA core and boot ROM)
# Bitbucket no longer serves the release zips, so build from the 3.1.2 tag,
# pinned to its commit.

FROM --platform=linux/amd64 ubuntu:22.04 AS exomizer

ARG EXOMIZER_COMMIT=df77c879ce2addc027043e5e80e3992a2ec99eb9

RUN apt-get update && \
	apt-get install -y --no-install-recommends ca-certificates git make gcc libc6-dev && \
	rm -rf /var/lib/apt/lists/*
RUN git init -q /exomizer && cd /exomizer && \
	git fetch -q --depth 1 https://bitbucket.org/magli143/exomizer.git ${EXOMIZER_COMMIT} && \
	git checkout -q FETCH_HEAD && \
	make -C src exomizer && \
	install -m 755 src/exomizer /usr/local/bin/exomizer

######################################################
# Stage 2: build environment

FROM --platform=linux/amd64 ubuntu:22.04 AS build

ARG QUARTUS_DIR

ENV DEBIAN_FRONTEND=noninteractive LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
RUN apt-get update && \
	apt-get install -y --no-install-recommends \
		ca-certificates locales git make gcc libc6-dev gawk unzip \
		gcc-arm-none-eabi libnewlib-arm-none-eabi \
		libglib2.0-0 libfontconfig1 libtcmalloc-minimal4 && \
	locale-gen en_US.UTF-8 && \
	rm -rf /var/lib/apt/lists/*

COPY --from=quartus ${QUARTUS_DIR} ${QUARTUS_DIR}
COPY --from=exomizer /usr/local/bin/exomizer /usr/local/bin/exomizer
ENV QUARTUS_ROOTDIR=${QUARTUS_DIR}/quartus
ENV PATH=${QUARTUS_DIR}/quartus/bin:${PATH}

WORKDIR /work/sd2snes

######################################################
# Stage 3: build sd2snes

FROM build

# local working copy of https://github.com/mrehkopf/sd2snes (build.sh clones it).
# The verilog and firmware sources are copied in separately so that the slow FPGA
# builds stay cached when only the firmware changes.

# --- FPGA ---
COPY ./sd2snes/verilog /work/sd2snes/verilog

# override verilog/settings.mk with Linux-specific Quartus paths:
COPY ./verilog-settings.mk verilog/settings.mk

# FPGA images (mk3 = Intel/Altera Cyclone IV E):
# fpga_mini.bi3 is embedded in the firmware; fpga_base.bi3 goes on the SD card.
RUN make -C verilog/sd2snes_mini mk3
RUN make -C verilog/sd2snes_base mk3

# --- firmware ---
# host utilities required by the firmware build (bin2c etc.):
COPY ./sd2snes/utils /work/sd2snes/utils
RUN make -C utils

COPY ./sd2snes/src /work/sd2snes/src
RUN make -C src/utils

# firmware images:
# Ubuntu 22.04's arm-none-eabi-gcc 10.3 reports false-positive maybe-uninitialized
# warnings that newer GCCs don't, and the firmware builds with -Werror; keep them
# as warnings. (CSTANDARD is appended to CFLAGS by src/Makefile.)
ARG FW_MAKEFLAGS="CSTANDARD=-std=gnu99 -Wno-error=maybe-uninitialized"
# firmware version string (shown as "v<FW_VERSION>"); empty = RELEASE_VERSION from src/VERSION:
ARG FW_VERSION=
RUN make -C src CONFIG=config-mk3 "${FW_MAKEFLAGS}" VERSION="${FW_VERSION}"
# -> src/obj-mk3/firmware.im3
RUN make -C src CONFIG=config-mk3-stm32 "${FW_MAKEFLAGS}" VERSION="${FW_VERSION}"
# -> src/obj-mk3-stm32/firmware.stm
