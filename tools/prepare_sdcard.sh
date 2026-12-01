#!/usr/bin/env bash
# Assemble the Raspberry Pi 3B boot payload (and optionally a flashable image).
set -euo pipefail
cd "$(dirname "$0")/.."

make BOARD=rpi3 all >/dev/null

out="build/rpi3/sdcard"
img="build/rpi3/sdcard.img"
firmware=(bootcode.bin start.elf fixup.dat LICENCE.broadcom)
overlay="overlays/disable-bt.dtbo"

mkdir -p "$out/overlays"
cp kernel/board/rpi3/config.txt "$out/config.txt"
cp build/rpi3/kernel8.img "$out/kernel8.img"

# 固件版本固定到分支名，可用 FW_REF 覆盖；不要依赖 master。
FW_REF="${FW_REF:-stable}"
base="https://raw.githubusercontent.com/raspberrypi/firmware/${FW_REF}/boot"

missing=()
for f in "${firmware[@]}" "$overlay"; do
  [ -f "$out/$f" ] || missing+=("$f")
done

if [ ${#missing[@]} -gt 0 ]; then
  for f in "${missing[@]}"; do
    if [ -f "boot/$f" ]; then
      echo "using bundled boot/$f"
      mkdir -p "$(dirname "$out/$f")"
      cp "boot/$f" "$out/$f"
    elif [ "${FETCH_FIRMWARE:-0}" = "1" ]; then
      echo "fetching $f ($FW_REF)"
      mkdir -p "$(dirname "$out/$f")"
      curl -fL --retry 3 -o "$out/$f" "$base/$f"
    else
      echo "missing firmware: $f" >&2
      echo "copy it into boot/$f, or set FETCH_FIRMWARE=1" >&2
      exit 1
    fi
  done
fi

cat > "$out/README.txt" <<'EOF'
SparkOS Raspberry Pi 3B boot partition

bootcode.bin  start.elf  fixup.dat  LICENCE.broadcom
overlays/disable-bt.dtbo
config.txt  kernel8.img

Firmware blobs come from https://github.com/raspberrypi/firmware (boot/),
included under LICENCE.broadcom.

Two ways to use this:

  1. Copy the contents of this directory to the root of the FIRST partition
     of a microSD card. That partition must be FAT32 on an MBR table.
     256 GB cards usually ship as GPT + exFAT and will NOT boot; repartition.

  2. Write build/rpi3/sdcard.img directly (MBR + FAT32, 64 MiB by default)
     with Raspberry Pi Imager or balenaEtcher. It is not large enough for a
     full card, so use option 1 if you want the whole card.

Serial console: 115200 8N1, 3.3 V USB-to-TTL adapter.
Do not connect adapter VCC or 5 V to the Pi GPIO header.

Expected output ends with:
  S4-U A=2 N=1 CLAIM=1 UQ=1 R=4 ARD=1
  S4-U done
EOF

echo "payload: $out"
ls -l "$out"

# ---- optional flashable image（MBR + FAT32，分区自 1 MiB 起）----
if [ "${MAKE_IMG:-1}" = "1" ]; then
  if command -v parted >/dev/null && command -v mformat >/dev/null && command -v mcopy >/dev/null; then
    size_mb="${IMG_MB:-64}"
    rm -f "$img"
    dd if=/dev/zero of="$img" bs=1M count="$size_mb" status=none
    parted -s "$img" mklabel msdos >/dev/null 2>&1
    parted -s "$img" mkpart primary fat32 1MiB 100% >/dev/null 2>&1
    parted -s "$img" set 1 lba on >/dev/null 2>&1
    mformat -i "$img@@1M" -F -v SPARKOS ::
    mmd -i "$img@@1M" ::/overlays
    for f in "$out"/*; do
      [ -f "$f" ] && mcopy -i "$img@@1M" "$f" ::/
    done
    mcopy -i "$img@@1M" "$out/$overlay" ::/overlays/
    echo "image: $img (${size_mb} MiB)"
    mdir -i "$img@@1M" ::/ | head -20
  else
    echo "skip image: need parted + mtools (mformat/mcopy)" >&2
  fi
fi
