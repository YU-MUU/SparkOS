# SparkOS — introduction

Repository: <https://github.com/YU-MUU/SparkOS>

[![DOI](https://zenodo.org/badge/github/1479511434.svg)](https://doi.org/10.5281/zenodo.24723244)

## The one-sentence version

A unikernel in AArch64 assembly whose only way to recognise anything is to
compare stored bytes for exact equality.

## Why there is no operating system

An agent built on exact byte comparison has an unusual requirement: the bytes
it compares must be the bytes the hardware produced. Every layer between the
sensor and the comparison is a place where two nominally identical
observations can become unequal — a driver that reorders samples, a buffer
that pads, a filesystem that transforms, a scheduler that interleaves.

SparkOS removes those layers by removing the layers themselves. The kernel is
the program. There is no C runtime, no libc, no POSIX, no system-call
boundary, and no dynamic loading. A single image boots, installs its vectors,
brings up a UART, and enters one loop.

## What the judgment layer does

Raw data live in static arenas. A record is a zone, an internal time, and a
byte string.

```text
present an observation
  add the record (zone, time, bytes)
  ask: does this zone already hold a record with these exact bytes?
    yes -> add an A index  (or an N index, if the match landed on a negated record)
    no  -> add an N index, and write a gap
```

A gap is not an error. It is an affirmative record: *the raw data are
insufficient at this point*. It lives on the affirmative side and indexes the
bytes it could not cover. A gap closes when those bytes are later matched.

Nothing is ever moved. A match adds an index; it does not copy, relocate, or
rewrite data. That is what keeps every index traceable to the bytes that
caused it.

| Index | Meaning |
|---|---|
| `A` | affirmed |
| `N` | compared and failed |
| `X` | two records from different zones share an internal time |
| `M` | produced by the action recorded elsewhere |

Records of the system's own judgments are stored the same way, in a record
zone, so they can be matched and labelled like sensor data.

## How observations become comparable

Raw pixels are not compared directly. A 16×12 grey frame is encoded into 16
units of 12 bytes: each unit covers a 4×3 block, each byte is a quantised
gradient direction.

The quantiser uses axis dominance and sign rather than an angle, so that an
assembly implementation and a Python implementation produce byte-identical
output. That property is checked at boot.

## How it is built

```text
kernel/arch/arm64/boot.S     entry, EL drop, UART, exception vectors, allocator
kernel/spark/spark.S         object tables, timer IRQ, behaviour scheduler
kernel/spark/whole.S         whole binding, active observation
kernel/spark/sensor.S        sensor/actuator rings, safety envelope
kernel/spark/unified.S       the single runtime loop
kernel/spark/judge.S         byte-exact judgment layer
kernel/board/{virt,rpi3}/    board constants and linker scripts
tests/                       dual-board boot test, purity gate
tools/                       SD-card payload builder
```

About 3,500 lines of assembly. The board is selected at assembly time; there
is no runtime platform detection.

## Verification

Two checks run on every build:

```text
dual-board boot    both profiles boot under QEMU and print an expected sequence
purity gate        the image links no C runtime and is statically linked
```

One of the asserted lines is the encoder check: the assembly encoder and the
Python reference encoder both produce 192 bytes whose FNV-1a value is
`2022565600`.

## What is not here

```text
no hardware validation — the image has never run on a physical board
no CSI driver, no camera input
no I2S driver, no microphone input
no I2C sensor drivers
no USB stack
no paging: the static data pool is on the order of kilobytes
no performance measurements
```

The Raspberry Pi 3B profile builds and boots under QEMU's `raspi3b` machine.
That is a different claim from "runs on a Pi", and this project does not make
the second claim.

## Relation to the Python implementation

The same judgment rules are implemented in Python (`V3B`, a separate
repository). The two share no code. The single property they are checked
against is the one this design depends on: identical bytes out of the encoder.

## Reading order

1. `README.md` — build and run
2. `kernel/spark/judge.S` — the judgment layer
3. `kernel/arch/arm64/boot.S` — where it starts
4. `tests/` — what is actually asserted

## License

AGPL-3.0-or-later. See `LICENSE`.
