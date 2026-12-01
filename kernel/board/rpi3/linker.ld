ENTRY(_start)
SECTIONS
{
    /* Raspberry Pi firmware (and QEMU raspi3b) load the kernel at 0x80000. */
    . = 0x00080000;
    .text : { KEEP(*(.text.boot)) *(.text*) }
    .rodata : { *(.rodata*) }
    .data : { *(.data*) }
    .bss : { __bss_start = .; *(.bss*) *(COMMON) __bss_end = .; }
    . = ALIGN(4096);
    __kernel_end = .;
}
