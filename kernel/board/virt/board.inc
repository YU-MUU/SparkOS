// SparkOS board profile: QEMU virt (GICv2 + PL011).
// Used as the portable CI profile; it is not a physical board.

.equ BOARD_IS_RPI3, 0
.equ BOARD_HAS_GIC, 1

// PL011 UART
.equ UART_BASE, 0x09000000
.equ UART_IBRD, 13              // 24 MHz UARTCLK / (16 * 115200)
.equ UART_FBRD, 1

// GICv2
.equ GIC_DIST_BASE, 0x08000000
.equ GIC_CPU_BASE, 0x08010000
.equ TIMER_IRQ, 30              // EL1 physical timer PPI

// No QA7 block on this machine.
.equ LOCAL_CTRL_BASE, 0x00000000

// Load / RAM layout
.equ BOARD_LOAD_ADDR, 0x40080000
.equ BOARD_RAM_BASE, 0x40000000
// 必须与 QEMU 的 -m 一致（tests/run_qemu.sh 用 -m 256）。
.equ BOARD_RAM_TOP,  0x50000000
