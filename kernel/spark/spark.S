// SparkOS S1: Spark-native object model in one image.
// Single address space, EL1, direct calls. No syscall/IPC boundary.
.include "board.inc"

.section .text
.global spark_init
.global spark_demo
.global s2_demo
.global s2_irq_handler

// ------------------------------------------------------------
// Spark init
// ------------------------------------------------------------
.global spark_init
spark_init:
    stp x29, x30, [sp, #-16]!
    // clear Spark object state
    ldr x0, =spark_state_start
    ldr x1, =spark_state_end
    mov x2, #0
1:  cmp x0, x1
    b.hs 2f
    str x2, [x0], #8
    b 1b
2:
    ldp x29, x30, [sp], #16
    ret

// ------------------------------------------------------------
// A/N table
// x0=x, x1=y, w2=label, w3=ground(Ard raw id, 0=无) -> index
// ------------------------------------------------------------
.global an_add
an_add:
    stp x29, x30, [sp, #-16]!
    mov w6, w3                  // 先保存 ground，x3 稍后要当索引用
    ldr x9, =an_n
    ldr x3, [x9]
    cmp x3, #8
    b.hs 9f
    ldr x4, =an_x
    strh w0, [x4, x3, lsl #1]
    ldr x4, =an_y
    strh w1, [x4, x3, lsl #1]
    ldr x4, =an_lab
    strb w2, [x4, x3]
    ldr x4, =an_kind
    mov w5, #0
    strb w5, [x4, x3]
    ldr x4, =an_zone
    strb w5, [x4, x3]
    ldr x4, =an_ground
    strb w6, [x4, x3]
    ldr x4, =an_claim
    mov w5, #0
    strb w5, [x4, x3]
    ldr x4, =an_active
    mov w5, #1
    strb w5, [x4, x3]
    add x3, x3, #1
    str x3, [x9]
    sub x0, x3, #1
    ldp x29, x30, [sp], #16
    ret
9:  mov x0, #-1
    ldp x29, x30, [sp], #16
    ret

// x0=x, x1=y, w2=zone -> x0=index (>=0) or -1
// 返回 -1 时，缺口已经登记：x1 = uq id (1-based)，容量满则 -1。
// 判定失败必须进 UQ —— 这一步在判定内部完成，调用方无权跳过。
.global an_observe
an_observe:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    stp x21, x22, [sp, #-16]!
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x9, =an_n
    ldr x10, [x9]
    mov x11, #0          // i
    mov x12, #0x7fffffff // best
    mov x13, #-1         // best index
1:  cmp x11, x10
    b.hs 4f
    ldr x14, =an_active
    ldrb w15, [x14, x11]
    cbz w15, 3f
    ldr x14, =an_kind
    ldrb w15, [x14, x11]
    cbnz w15, 3f                // 缺口认识不参与位置匹配
    ldr x14, =an_x
    ldrh w15, [x14, x11, lsl #1]
    sub w15, w15, w0
    mul w15, w15, w15
    ldr x14, =an_y
    ldrh w16, [x14, x11, lsl #1]
    sub w16, w16, w1
    mul w16, w16, w16
    add w15, w15, w16
    cmp w15, w12
    b.hs 3f
    mov w12, w15
    mov x13, x11
3:  add x11, x11, #1
    b 1b
4:  cmp x13, #-1
    b.eq obs_miss
    cmp w12, #8
    b.hi obs_miss
    // 判定成功：此前若在同一处登记过缺口，现在它不再被检测到 -> 关闭
    mov x0, x19
    mov x1, x20
    mov w2, w21
    mov w3, w13
    bl an_close_short
    mov x0, x13
    mov x1, #0
    b 6f
obs_miss:
    // 当前 Ard 覆盖不足：登记缺口，不留给调用方决定
    mov x0, x19
    mov w1, w20
    mov w2, w21
    bl an_add_short
    mov x1, x0
    mov x0, #-1
6:  ldp x21, x22, [sp], #16
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// 单一的 A→N 迁移路径。
// w0 = A 表索引, w1 = 否定理由（A 表索引，该认识的 an_ground 指向 Ard）
an_negate:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    mov x19, x0
    mov x20, x1
    ldr x9, =an_active
    mov w10, #0
    strb w10, [x9, x19]
    ldr x9, =claim_n
    ldr x10, [x9]
    cmp x10, #8
    b.hs 2f
    ldr x9, =an_lab
    ldrb w11, [x9, x19]
    ldr x9, =claim_target
    strb w11, [x9, x10]
    ldr x9, =claim_ground
    strb w20, [x9, x10]
    ldr x9, =claim_status
    mov w12, #1
    strb w12, [x9, x10]
    // 反向指针：这条 A（现在是 N）对应的 claim
    ldr x9, =an_claim
    add w12, w10, #1
    strb w12, [x9, x19]
    add x10, x10, #1
    ldr x9, =claim_n
    str x10, [x9]
    // R：这件事是"否定了某物"
    mov w0, #2
    mov w1, w11
    mov x2, x20
    bl r_add
2:  ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// w0=label, w1=否定理由（A 表索引）-> x0=索引 or -1
.global an_falsify
an_falsify:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    stp x21, x22, [sp, #-16]!
    mov x19, x0
    mov x20, x1
    ldr x9, =an_n
    ldr x10, [x9]
    mov x11, #0
1:  cmp x11, x10
    b.hs 4f
    ldr x12, =an_lab
    ldrb w13, [x12, x11]
    cmp w13, w19
    b.ne 3f
    ldr x12, =an_active
    ldrb w13, [x12, x11]
    cbz w13, 3f
    mov x21, x11
    mov x0, x11
    mov x1, x20
    bl an_negate
    mov x0, x21
    b 5f
3:  add x11, x11, #1
    b 1b
4:  mov x0, #-1
5:  ldp x21, x22, [sp], #16
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// ------------------------------------------------------------
// "Ard 不足"：A 区里的一条肯定认识
// x0=x, w1=y, w2=zone -> index or -1
// 不成立独立的缺口区。缺口就是一条关于 Ard 的肯定认识。
// ------------------------------------------------------------
an_add_short:
    stp x29, x30, [sp, #-16]!
    ldr x9, =an_n
    ldr x3, [x9]
    cmp x3, #8
    b.hs 9f
    ldr x4, =an_x
    strh w0, [x4, x3, lsl #1]
    ldr x4, =an_y
    strh w1, [x4, x3, lsl #1]
    ldr x4, =an_lab
    add w5, w3, #128            // 缺口认识的标签 = 0x80 + 索引
    strb w5, [x4, x3]
    ldr x4, =an_kind
    mov w5, #1
    strb w5, [x4, x3]
    ldr x4, =an_zone
    strb w2, [x4, x3]
    ldr x4, =an_ground
    mov w5, #0
    strb w5, [x4, x3]
    ldr x4, =an_claim
    strb w5, [x4, x3]
    ldr x4, =an_active
    mov w5, #1
    strb w5, [x4, x3]
    add x3, x3, #1
    str x3, [x9]
    sub x0, x3, #1
    b 8f
9:  mov x0, #-1
8:  ldp x29, x30, [sp], #16
    ret

// 同处同区复判成功 -> 这条"Ard 不足"不再成立，迁入 N 区
// x0=x, w1=y, w2=zone, w3=匹配到的索引
an_close_short:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    mov x19, x0
    mov x20, x1
    ldr x9, =an_n
    ldr x10, [x9]
    mov x11, #0
1:  cmp x11, x10
    b.hs 2f
    ldr x9, =an_kind
    ldrb w12, [x9, x11]
    cmp w12, #1
    b.ne 3f
    ldr x9, =an_active
    ldrb w12, [x9, x11]
    cbz w12, 3f
    ldr x9, =an_zone
    ldrb w12, [x9, x11]
    cmp w12, w2
    b.ne 3f
    ldr x9, =an_x
    ldrh w12, [x9, x11, lsl #1]
    cmp w12, w19
    b.ne 3f
    ldr x9, =an_y
    ldrh w12, [x9, x11, lsl #1]
    cmp w12, w20
    b.ne 3f
    // 理由 = 匹配到的 A 认识索引；它的 an_ground 指向 Ard
    mov x0, x11
    mov x1, x3
    bl an_negate
    b 2f
3:  add x11, x11, #1
    b 1b
2:  ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// ------------------------------------------------------------
// Ard: static arena, records, dedup, owner, refs, zone
// x0=src ptr, x1=len, w2=owner id, w3=zone(0..5) -> x0=raw id 1-based or -1
// zone: S=0 F=1 M=2 P=3 H=4 T=5
// ------------------------------------------------------------
.global ard_add
.global ard_add
ard_add:
    stp x29, x30, [sp, #-16]!
    // dedup exact data among existing records
    ldr x9, =ard_n
    ldr x10, [x9]
    mov x11, #0
1:  cmp x11, x10
    b.hs 4f
    ldr x12, =ard_len
    ldrb w13, [x12, x11]
    cmp w13, w1
    b.ne 3f
    // 同字节但不同区，是两个不同的原始数据
    ldr x12, =ard_zone
    ldrb w14, [x12, x11]
    cmp w14, w3
    b.ne 3f
    ldr x12, =ard_off
    ldrb w13, [x12, x11]
    ldr x12, =ard_pool
    add x12, x12, x13
    mov x14, x0
    mov x15, x1
2:  cbz x15, 5f
    ldrb w16, [x12], #1
    ldrb w17, [x14], #1
    cmp w16, w17
    b.ne 3f
    sub x15, x15, #1
    b 2b
3:  add x11, x11, #1
    b 1b
4:  // new record
    cmp x10, #8
    b.hs 9f
    ldr x12, =ard_used
    ldr x13, [x12]
    add x14, x13, x1
    cmp x14, #4096
    b.hi 9f
    str x14, [x12]
    ldr x12, =ard_off
    strb w13, [x12, x10]
    ldr x12, =ard_len
    strb w1, [x12, x10]
    ldr x12, =ard_owner
    strb w2, [x12, x10]
    ldr x12, =ard_zone
    strb w3, [x12, x10]
    ldr x12, =ard_refs
    mov w14, #1
    strb w14, [x12, x10]
    ldr x12, =ard_pool
    add x12, x12, x13
    mov x14, x0
    mov x15, x1
6:  cbz x15, 7f
    ldrb w16, [x14], #1
    strb w16, [x12], #1
    sub x15, x15, #1
    b 6b
7:  add x10, x10, #1
    str x10, [x9]
    mov x0, x10
    b 8f
5:  // duplicate: bump refs
    ldr x12, =ard_refs
    ldrb w13, [x12, x11]
    add w13, w13, #1
    strb w13, [x12, x11]
    add x0, x11, #1
8:  ldp x29, x30, [sp], #16
    ret
9:  mov x0, #-1
    ldp x29, x30, [sp], #16
    ret

// ------------------------------------------------------------
// R ring
// w0=type, w1=ref, w2=value
// ------------------------------------------------------------
.global r_add
.global r_add
r_add:
    stp x29, x30, [sp, #-16]!
    ldr x9, =r_n
    ldr x10, [x9]
    cmp x10, #64
    b.hs 1f
    ldr x11, =r_type
    strb w0, [x11, x10]
    ldr x11, =r_ref
    strb w1, [x11, x10]
    ldr x11, =r_val
    strb w2, [x11, x10]
    add x10, x10, #1
    str x10, [x9]
1:  ldp x29, x30, [sp], #16
    ret

// ------------------------------------------------------------
// Timer tick: wait one 100ms tick
// ------------------------------------------------------------
spark_wait_tick:
    stp x29, x30, [sp, #-16]!
    mrs x0, cntfrq_el0
    mov x1, #10
    udiv x0, x0, x1
    mrs x1, cntpct_el0
    add x1, x1, x0
1:  mrs x2, cntpct_el0
    cmp x2, x1
    b.lo 1b
    ldr x0, =spark_ticks
    ldr x1, [x0]
    add x1, x1, #1
    str x1, [x0]
    ldp x29, x30, [sp], #16
    ret

// ------------------------------------------------------------
// S1 demo: boot directly into Spark core
// ------------------------------------------------------------
spark_demo:
    stp x29, x30, [sp, #-16]!
    bl spark_init
    ldr x0, =msg_s1
    bl puts

    // Ard HELLO owner 1
    ldr x0, =hello
    mov x1, #5
    mov w2, #1
    mov w3, #1              // F 区
    bl ard_add
    mov x20, x0
    mov w0, #0
    mov x1, x20
    mov w2, #1
    bl r_add

    // A1/A2
    mov x0, #10
    mov x1, #10
    mov w2, #'1'
    mov w3, #0
    bl an_add
    mov x0, #90
    mov x1, #90
    mov w2, #'2'
    mov w3, #0
    bl an_add

    // observe A1
    mov x0, #10
    mov x1, #10
    mov w2, #1              // F 区
    bl an_observe
    mov x21, x0
    // observe 50,50 -> miss，缺口由判定自己登记
    mov x0, #50
    mov x1, #50
    mov w2, #1
    bl an_observe
    cmp x0, #-1
    b.ne 2f
    mov x22, x1
    mov w0, #1
    mov x1, x22
    mov w2, #0
    bl r_add
2:
    // add A3 at 50,50
    mov x0, #50
    mov x1, #50
    mov w2, #'3'
    mov w3, w20
    bl an_add
    mov x0, #50
    mov x1, #50
    mov w2, #1
    bl an_observe

    // 缺口在上一句 an_observe 里已被判定关闭，不再由搬运方 resolve

    // falsify A3 with ground A1
    mov w0, #'3'
    mov w1, #0
    bl an_falsify
    mov x23, x0
    mov w0, #10
    mov w1, #3
    mov w2, #1
    bl r_add

    // timer ticks
    mov x24, #3
3:  bl spark_wait_tick
    subs x24, x24, #1
    b.ne 3b

    // count active A
    ldr x9, =an_n
    ldr x21, [x9]
    mov x20, #0
    mov x10, #0
.count:
    cmp x10, x21
    b.hs .counted
    ldr x9, =an_active
    ldrb w11, [x9, x10]
    cbz w11, .cnext
    add x20, x20, #1
.cnext:
    add x10, x10, #1
    b .count
.counted:
    // report
    ldr x0, =msg_a
    bl puts
    mov x0, x20
    bl putu
    ldr x0, =msg_n
    bl puts
    sub x0, x21, x20
    bl putu
    ldr x0, =msg_claim
    bl puts
    ldr x0, =claim_n
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_r
    bl puts
    ldr x0, =r_n
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_ard
    bl puts
    ldr x0, =ard_n
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_ticks
    bl puts
    ldr x0, =spark_ticks
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =newline
    bl puts
    ldr x0, =msg_s1_done
    bl puts
    ldp x29, x30, [sp], #16
    ret

// ------------------------------------------------------------
// S2: timer IRQ + periodic behavior scheduler
// IRQ backend is selected by the board profile:
//   virt -> GICv2 (IRQ 30)
//   rpi3 -> BCM2836/2837 QA7 local routing (CNTPNSIRQ)
// ------------------------------------------------------------
.global s2_init
s2_init:
    stp x29, x30, [sp, #-16]!
.if BOARD_HAS_GIC
    // GIC distributor
    ldr x0, =GIC_DIST_BASE
    mov w1, #1
    str w1, [x0]                  // GICD_CTLR
    mov w1, #1
    lsl w1, w1, #TIMER_IRQ
    str w1, [x0, #0x100]          // enable the timer PPI
    mov w1, #0
    strb w1, [x0, #0x400 + TIMER_IRQ] // priority 0
    // GIC CPU interface
    ldr x0, =GIC_CPU_BASE
    mov w1, #0xF0
    str w1, [x0, #4]              // PMR
    mov w1, #1
    str w1, [x0]                  // GICC_CTLR
.else
    // QA7 TIMERCONTROL[core] bit 1 enables CNTPNSIRQ on this core's IRQ line.
    mrs x0, mpidr_el1
    and x0, x0, #0xff
    ldr x1, =LOCAL_CTRL_BASE
    add x1, x1, #QA7_TIMERCONTROL
    mov w2, #(1 << QA7_IRQ_CNTPNSIRQ)
    str w2, [x1, x0, lsl #2]
.endif
    // generic timer 10 Hz
    mrs x0, cntfrq_el0
    mov x1, #10
    udiv x0, x0, x1
    msr cntp_tval_el0, x0
    mov x1, #1
    msr cntp_ctl_el0, x1
    isb
    dsb sy
    msr daifclr, #2               // unmask IRQ
    ldp x29, x30, [sp], #16
    ret

s2_irq_handler:
    // minimal IRQ frame, no nested function calls
    stp x0, x1, [sp, #-32]!
    stp x2, x30, [sp, #16]
.if BOARD_HAS_GIC
    ldr x0, =GIC_CPU_BASE
    ldr w1, [x0, #0x0C]           // IAR
    and w2, w1, #0x3FF
    // EOI early; it is independent of handler work
    ldr x1, =GIC_CPU_BASE
    str w2, [x1, #0x10]
    cmp w2, #TIMER_IRQ
    b.ne 2f
.else
    // QA7 IRQSRC[core] bit 1 tells us this is CNTPNSIRQ.
    mrs x0, mpidr_el1
    and x0, x0, #0xff
    ldr x1, =LOCAL_CTRL_BASE
    add x1, x1, #QA7_IRQSRC
    ldr w2, [x1, x0, lsl #2]
    tbnz w2, #QA7_IRQ_CNTPNSIRQ, 1f
    b 2f
1:
.endif
    // rearm timer
    mrs x0, cntfrq_el0
    mov x2, #10
    udiv x0, x0, x2
    msr cntp_tval_el0, x0
    // tick
    ldr x0, =s2_irq_count
    ldr x1, [x0]
    add x1, x1, #1
    str x1, [x0]
2:  ldp x2, x30, [sp, #16]
    ldp x0, x1, [sp], #32
    eret

.global s2_wait_irq
s2_wait_irq:
    // wait for s2_irq_count to advance
    stp x29, x30, [sp, #-16]!
    ldr x9, =s2_irq_count
    ldr x10, [x9]
1:  wfi
    ldr x11, [x9]
    cmp x11, x10
    b.eq 1b
    ldp x29, x30, [sp], #16
    ret

// one scheduling tick; called from normal context after an IRQ
.global s2_schedule_tick
s2_schedule_tick:
    stp x29, x30, [sp, #-16]!
    ldr x0, =s2_tick
    ldr x1, [x0]
    add x1, x1, #1
    str x1, [x0]
    // behaviors: period[1,3,5], deadline[1,5,10]
    mov x9, #0
    ldr x10, =beh_period
    ldr x11, =beh_deadline
    ldr x12, =beh_last
    ldr x13, =beh_runs
    ldr x14, =beh_misses
1:  cmp x9, #3
    b.hs 9f
    mov x15, x1
    ldrb w16, [x10, x9]
    udiv x17, x15, x16
    msub x17, x17, x16, x15
    cbnz x17, 2f
    // due: run
    ldrb w16, [x13, x9]
    add w16, w16, #1
    strb w16, [x13, x9]
    strb w1, [x12, x9]
    b 3f
2:  // not due: check deadline
    ldrb w16, [x12, x9]
    sub x17, x1, x16
    ldrb w18, [x11, x9]
    cmp x17, x18
    b.ls 3f
    ldrb w16, [x14, x9]
    add w16, w16, #1
    strb w16, [x14, x9]
3:  add x9, x9, #1
    b 1b
9:  ldp x29, x30, [sp], #16
    ret

s2_demo:
    stp x29, x30, [sp, #-16]!
    bl s2_init
    ldr x0, =msg_s2
    bl puts
    mov x20, #6
1:  bl s2_wait_irq
    bl s2_schedule_tick
    subs x20, x20, #1
    b.ne 1b
    // stop timer
    msr cntp_ctl_el0, xzr
    msr daifset, #2
    ldr x0, =msg_irq_count
    bl puts
    ldr x0, =s2_irq_count
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_sched
    bl puts
    ldr x0, =beh_runs
    ldrb w1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_cog
    bl puts
    ldr x0, =beh_runs
    ldrb w1, [x0, #1]
    mov x0, x1
    bl putu
    ldr x0, =msg_idle
    bl puts
    ldr x0, =beh_runs
    ldrb w1, [x0, #2]
    mov x0, x1
    bl putu
    ldr x0, =msg_miss
    bl puts
    ldr x0, =beh_misses
    ldrb w1, [x0]
    add w1, w1, #0
    mov x0, x1
    bl putu
    ldr x0, =newline
    bl puts
    ldr x0, =msg_s2_done
    bl puts
    ldp x29, x30, [sp], #16
    ret

.section .rodata
msg_s1:      .asciz "SparkOS S1 (Spark-native unikernel)\n"
msg_a:       .asciz "SPARK A="
msg_n:       .asciz " N="
msg_uq:      .asciz " UQ="
msg_claim:   .asciz " CLAIM="
msg_r:       .asciz " R="
msg_ard:     .asciz " ARD="
msg_ticks:   .asciz " TICKS="
msg_s1_done: .asciz "S1 done\n"
msg_s2:      .asciz "SparkOS S2 (behavior schedule)\n"
msg_irq_count: .asciz "S2 irq="
msg_sched:   .asciz " SCHED control="
msg_cog:     .asciz " cognition="
msg_idle:    .asciz " idle="
msg_miss:    .asciz " misses="
msg_s2_done: .asciz "S2 done\n"
beh_period: .byte 1,3,5
beh_deadline: .byte 1,5,10
hello:       .asciz "HELLO"

.section .bss
.align 3
spark_state_start:
.global an_n
.global an_n
an_n:       .skip 8
.global an_x
an_x:       .skip 16
.global an_y
an_y:       .skip 16
.global an_lab
an_lab:     .skip 8
.global an_kind
an_kind:    .skip 8
.global an_zone
an_zone:    .skip 8
.global an_ground
an_ground:  .skip 8
.global an_claim
an_claim:   .skip 8
.global an_active
an_active:  .skip 8
.global claim_n
claim_n:    .skip 8
.global claim_target
claim_target: .skip 8
.global claim_ground
claim_ground: .skip 8
claim_status: .skip 8
.global ard_n
ard_n:      .skip 8
ard_used:   .skip 8
ard_off:    .skip 8
ard_len:    .skip 8
ard_owner:  .skip 8
ard_zone:   .skip 8
ard_refs:   .skip 8
ard_pool:   .skip 4096
.global r_n
r_n:        .skip 8
r_type:     .skip 64
r_ref:      .skip 64
r_val:      .skip 64
spark_ticks: .skip 8
s2_irq_count: .skip 8
.global s2_tick
s2_tick:    .skip 8
beh_last:   .skip 8
beh_runs:   .skip 8
beh_misses: .skip 8
spark_state_end:
