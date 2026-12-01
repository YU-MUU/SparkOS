# SparkOS

A bare-metal AArch64 unikernel written entirely in assembly: no C runtime, no
libc, no POSIX, no system-call boundary. One image, one loop, and a judgment
layer whose only operation is comparing stored bytes for exact equality.

Repository: <https://github.com/YU-MUU/SparkOS>

**Software** [![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.24723244.svg)](https://doi.org/10.5281/zenodo.24723244)
**Paper** [![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.24723623.svg)](https://doi.org/10.5281/zenodo.24723623)

> **Status: QEMU only.** This code has never run on physical hardware. It
> builds and boots under QEMU for two profiles; it has not been flashed to a
> board. See [`INTRO.en.md`](INTRO.en.md) for what that means in detail.

**Read this first:** [English introduction](INTRO.en.md) ·
[中文简介](INTRO.zh.md)

## Paper

*SparkOS: A Bare-Metal AArch64 Unikernel with Byte-Exact Judgment* —
<https://doi.org/10.5281/zenodo.24723623> (version v0.1.0: <https://doi.org/10.5281/zenodo.24723624>).
PDF and LaTeX source are archived with the paper record.

## Build

Requires `aarch64-linux-gnu-*` and `qemu-system-aarch64`.

```bash
make BOARD=virt all      # QEMU virt image
make BOARD=rpi3 all      # Raspberry Pi 3B image
make test                # boot both profiles, assert expected output
```

## What it does

```text
an observation is stored as (zone, internal time, bytes)
it is compared against previously stored records in the same zone
  match   -> add an index; nothing is moved
  no match -> add an index and record a gap ("raw data insufficient here")
```

Records of the system's own judgments are stored the same way, so they can be
matched and labelled like sensor data.

## What it does not do

No hardware validation, no camera input, no audio input, no I2C sensors, no
USB, no paging, no performance measurements. [`INTRO.en.md`](INTRO.en.md)
lists these in full.

## License

AGPL-3.0-or-later. See [`LICENSE`](LICENSE).
