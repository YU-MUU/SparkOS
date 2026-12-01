// SparkOS board profile: Raspberry Pi 3 Model B (BCM2837, Cortex-A53 x4).
// Reference board; QEMU models it as -M raspi3b.
//
// Peripherals follow the public BCM2835 ARM Peripherals manual and the
// BCM2836/2837 QA7 ARM-local peripherals document (QA7_rev3.4).

.equ BOARD_IS_RPI3, 1
.equ BOARD_HAS_GIC, 0           // BCM2837 has no GIC; QA7 is the CPU-local IRQ block

// PL011 UART0 on GPIO14/15
.equ UART_BASE, 0x3F201000
.equ UART_IBRD, 26              // 48 MHz UARTCLK / (16 * 115200)
.equ UART_FBRD, 3
.equ GPIO_BASE, 0x3F200000
.equ GPIO_FSEL1, 0x04           // GPIO10..19 function select

// The QA7 block routes CNTPNSIRQ instead of a GIC.
.equ GIC_DIST_BASE, 0x00000000
.equ GIC_CPU_BASE, 0x00000000
.equ TIMER_IRQ, 0

// BCM2836/2837 QA7 ARM-local control block
.equ LOCAL_CTRL_BASE, 0x40000000
.equ QA7_TIMERCONTROL, 0x40     // + 4 * core
.equ QA7_IRQSRC, 0x60           // + 4 * core
.equ QA7_IRQ_CNTPNSIRQ, 1       // bit 1

// Raspberry Pi firmware loads kernel8.img at 0x80000.
.equ BOARD_LOAD_ADDR, 0x00080000
.equ BOARD_RAM_BASE, 0x00000000
// ARM 可用内存上界。必须与 config.txt 的 gpu_mem 一致：
//   1 GiB - gpu_mem=64 MiB = 0x3C000000
// 分配器越过这条线就会写进 GPU 保留区。
.equ BOARD_RAM_TOP,  0x3C000000
