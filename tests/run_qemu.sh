#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if ! qemu-system-aarch64 -M help | grep -q '^raspi3b '; then
  echo "QEMU does not provide the raspi3b machine (needs qemu-system-arm >= 2.12)" >&2
  exit 1
fi

COMMON=(
  "vectors ok"
  "EL=1"
  "svc returned"
  "timer ok"
  "S0 done"
  "SparkOS S4-U"
  "S4-U sensor=80 cmd=-30"
  "S4-U whole A=W1"
  "S4-U active final=6 steps=3"
  "S4-U method=0 score=2 candidates=2"
  "S4-U safety clamp=1"
  "S4-U A=2 N=2 N2C=2 GND=1 CLAIM=2 SHORT=0 R=3 ARD=1"
  "S4-U judge A=1 N=2 GAP=2 CLOSED=1 X=1 REC=3 LAB=130893493 REW=0"
  "S4-U METH=1 TOP=11 SIM=75"
  "S4-U HRAMP=3"
  "S4-U VRAMP=2"
  "S4-U UNITS=2022565600"
  "S4-U done"
)

check_board() {
  local board="$1" tag="$2" machine log s
  case "$board" in
    virt) machine="-M virt -cpu cortex-a57 -m 256" ;;
    rpi3) machine="-M raspi3b -m 1024" ;;
    *) echo "unknown board: $board"; exit 1 ;;
  esac
  log="build/$board/serial.log"
  echo "== $board"
  # shellcheck disable=SC2086
  # -nic none：不加默认网卡，避免依赖宿主机的 efi-virtio.rom
  timeout 8 qemu-system-aarch64 $machine -nographic -nic none \
      -kernel "build/$board/sparkos.elf" > "$log" 2>&1 || true
  for s in "SparkOS 0.1 [$tag]" "${COMMON[@]}"; do
    if ! grep -qF "$s" "$log"; then
      echo "missing on $board: $s"
      cat "$log"
      exit 1
    fi
  done
  cat "$log"
}

make BOARD=virt all >/dev/null
make BOARD=rpi3 all >/dev/null
check_board virt virt
check_board rpi3 rpi3
bash tests/check_pure.sh
