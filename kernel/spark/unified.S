// SparkOS S4-U: one unified boot loop (objects + scheduler + whole + sensors).
.section .text
.global s4_unified

s4_unified:
    stp x29, x30, [sp, #-16]!
    ldr x0, =msg_u
    bl puts

    // Spark object seed
    bl spark_init
    mov x0, #10
    mov x1, #10
    mov w2, #'1'
    mov w3, #0               // 无 Ard 依据
    bl an_add
    mov x0, #95
    mov x1, #95
    mov w2, #'2'
    mov w3, #0
    bl an_add
    // ambiguous observation -> UQ
    mov x0, #50
    mov x1, #50
    mov w2, #1              // F 区
    bl an_observe
    cmp x0, #-1
    b.ne 2f
    mov w20, w1             // 缺口由判定自己登记，直接取 id
    mov w0, #1
    mov x1, x20
    mov w2, #0
    bl r_add
2:
    // ---- UQ -> A/N 判定给方法 -> 预期值 -> 排序 ----
    // 预期值用奖励机制的量级算，但不是奖惩；奖惩在执行之后发生。
    // 方法由判定机制产生，不是从 A 区单独列出来的：
    //   A 侧（active 节点）  判"逼近它能否闭合缺口"：距离 <= 3500 判 A，否则判 N
    //   N 侧（已被否定的槽） 判 N，理由沿用原 claim 的 ground
    // 只有判 A 的进入可用方法；判 N 的带着理由留下。
    // 没有"Ard 不足"这条认识就不生成方法
    ldr x9, =an_n
    ldr x10, [x9]
    ldr x11, =an_kind
    mov x12, #0
    mov x13, #0
short_scan:
    cmp x12, x10
    b.hs short_scan_done
    ldrb w14, [x11, x12]
    cmp w14, #1
    b.ne short_scan_next
    ldr x9, =an_active
    ldrb w14, [x9, x12]
    cbz w14, short_scan_next
    add x13, x13, #1
short_scan_next:
    add x12, x12, #1
    b short_scan
short_scan_done:
    cbz x13, method_skip
    ldr x9, =an_n
    ldr x10, [x9]

    ldr x9, =an_n
    ldr x10, [x9]              // 候选来自 A 与 N 两侧的所有槽
    cbz x10, method_skip
    mov x12, #0                // node index
    mov x13, #0                // candidate count
method_gen:
    cmp x12, x10
    b.hs method_pick
    ldr x9, =an_kind
    ldrb w14, [x9, x12]
    cmp w14, #1
    b.eq method_gen_next       // 缺口认识不参与候选
    ldr x9, =an_active
    ldrb w14, [x9, x12]
    cbz w14, method_negated

    // A 侧：按可达性判定
    ldr x9, =an_x
    ldrh w14, [x9, x12, lsl #1]
    sub w14, w14, #50
    mul w14, w14, w14
    ldr x9, =an_y
    ldrh w15, [x9, x12, lsl #1]
    sub w15, w15, #50
    mul w15, w15, w15
    add w14, w14, w15
    cmp w14, #3500
    b.hi method_unreach
    mov x16, #2                 // 预期收益 +2（奖励量级，未记账）
    mov x17, #0
    b method_rec
method_unreach:
    mov x16, #-1                // N: 不可达 -1
    mov x17, #0
    b method_rec

method_negated:
    // N 侧：该槽已被否定，判 N，理由沿用原 claim 的 ground
    mov x16, #-1
    ldr x9, =an_lab
    ldrb w15, [x9, x12]         // label
    mov x14, #0                 // claim index
    ldr x9, =claim_n
    ldr x9, [x9]
    ldr x11, =claim_target
neg_scan:
    cmp x14, x9
    b.hs neg_none
    ldrb w0, [x11, x14]
    cmp w0, w15
    b.eq neg_found
    add x14, x14, #1
    b neg_scan
neg_found:
    ldr x11, =claim_ground
    ldrb w17, [x11, x14]
    b method_rec
neg_none:
    mov x17, #0
    b method_rec

method_rec:
    ldr x9, =method_score
    str x16, [x9, x13, lsl #3]
    ldr x9, =method_node
    str x12, [x9, x13, lsl #3]
    ldr x9, =method_ground
    str x17, [x9, x13, lsl #3]
    add x13, x13, #1
method_gen_next:
    add x12, x12, #1
    b method_gen

method_pick:
    cbz x13, method_skip
    ldr x9, =method_score
    ldr x17, [x9]
    mov x18, #0
    mov x12, #1
method_cmp:
    cmp x12, x13
    b.hs method_report
    ldr x16, [x9, x12, lsl #3]
    cmp x16, x17
    b.le method_next
    mov x18, x12
    mov x17, x16
method_next:
    add x12, x12, #1
    b method_cmp

method_report:
    ldr x0, =msg_method
    bl puts
    ldr x9, =method_node
    ldr x0, [x9, x18, lsl #3]
    bl putu
    ldr x0, =msg_mscore
    bl puts
    mov x0, x17
    bl puti
    ldr x0, =msg_mof
    bl puts
    mov x0, x13
    bl putu
    ldr x0, =newline
    bl puts
method_skip:

    // Ard raw frame
    ldr x0, =frames + 6*64
    mov x1, #64
    mov w2, #2
    mov w3, #1              // F 区
    bl ard_add
    mov x21, x0
    // 新数据带来新的肯定认识
    mov x0, #50
    mov x1, #50
    mov w2, #'3'
    mov w3, w21              // 这条肯定的理由就是刚存下的 raw frame
    bl an_add
    // 同一处再判一次：不再检测到 Ard 不足 -> 缺口由判定关闭
    mov x0, #50
    mov x1, #50
    mov w2, #1
    bl an_observe
    // falsify
    mov w0, #'3'
    mov w1, #0               // 否定理由 = A 表索引 0（即 '1'）
    bl an_falsify

    // timer IRQ
    bl s2_init
    mov x22, #0
.loop:
    cmp x22, #6
    b.hs .after
    bl s2_wait_irq
    bl s2_schedule_tick

    // virtual sensor: 80,60,40,20,0,-20
    ldr x9, =s2_tick
    ldr x10, [x9]
    mov x11, #80
    mov x12, #10
    // value = 80 - (tick-1)*10
    sub x13, x10, #1
    mul x13, x13, x12
    sub x11, x11, x13
    mov x0, x11
    mov x1, x10
    bl sensor_push
    bl sensor_pop
    cbz x2, .next
    mov x23, x0
    mov x24, x1
    mov x0, #50
    sub x0, x0, x23
    mov x1, x24
    add x1, x1, #10
    bl actuator_submit
    // drain one
    bl actuator_pop
    // report sensor
    ldr x0, =msg_sensor
    bl puts
    mov x0, x23
    bl puti
    ldr x0, =msg_cmd
    bl puts
    mov x0, #50
    sub x0, x0, x23
    bl puti
    ldr x0, =newline
    bl puts
.next:
    add x22, x22, #1
    b .loop
.after:
    // whole on frame 6
    ldr x0, =frames + 6*64
    bl whole_bind
    ldr x0, =msg_whole
    bl puts
    ldr x0, =whole_label
    ldrb w1, [x0]
    mov x0, x1
    bl putc
    ldr x0, =newline
    bl puts
    // active scan
    mov x9, #2
    mov x10, #0
    ldr x12, =occ
    ldrb w13, [x12, x9]
1:  cmp w13, #20
    b.ls 5f
    mov x11, x9
2:  cmp x11, #7
    b.hs 3f
    add x11, x11, #1
    ldrb w14, [x12, x11]
    cmp w14, w13
    b.lo 4f
    b 2b
3:  mov x11, x9
2:  cmp x11, #0
    b.eq 5f
    sub x11, x11, #1
    ldrb w14, [x12, x11]
    cmp w14, w13
    b.lo 4f
    b 2b
4:  mov x9, x11
    mov w13, w14
    add x10, x10, #1
    b 1b
5:  ldr x0, =msg_active
    bl puts
    mov x0, x9
    bl putu
    ldr x0, =msg_steps
    bl puts
    mov x0, x10
    bl putu
    ldr x0, =newline
    bl puts

    // over-limit actuator
    mov x0, #150
    mov x1, #20
    bl actuator_submit
    ldr x0, =msg_clamp
    bl puts
    ldr x0, =act_clamped
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =newline
    bl puts

    // count active A
    ldr x9, =an_n
    ldr x20, [x9]
    mov x21, #0
    mov x10, #0
.count:
    cmp x10, x20
    b.hs .counted
    ldr x9, =an_active
    ldrb w11, [x9, x10]
    cbz w11, .cnext
    add x21, x21, #1
.cnext:
    add x10, x10, #1
    b .count
.counted:
    // report
    ldr x0, =msg_report
    bl puts
    mov x0, x21
    bl putu
    ldr x0, =msg_n
    bl puts
    sub x0, x20, x21
    bl putu
    // GND：有多少条否定的理由能经 A 表回到 Ard
    ldr x9, =claim_n
    ldr x10, [x9]
    mov x22, #0
    mov x11, #0
gnd_loop:
    cmp x11, x10
    b.hs gnd_done
    ldr x9, =claim_ground
    ldrb w12, [x9, x11]
    ldr x9, =an_n
    ldrb w13, [x9]
    cmp w12, w13
    b.hs gnd_next
    ldr x9, =an_ground
    ldrb w12, [x9, x12]
    cbz w12, gnd_next
    add x22, x22, #1
gnd_next:
    add x11, x11, #1
    b gnd_loop
gnd_done:
    // N2C：每个已否定的槽能否 O(1) 指回自己的 claim
    ldr x9, =an_n
    ldr x10, [x9]
    mov x21, #0
    mov x11, #0
n2c_loop:
    cmp x11, x10
    b.hs n2c_done
    ldr x9, =an_active
    ldrb w12, [x9, x11]
    cbnz w12, n2c_next          // 只看 N 区
    ldr x9, =an_claim
    ldrb w12, [x9, x11]
    cbz w12, n2c_next
    sub w12, w12, #1
    ldr x9, =claim_target
    ldrb w13, [x9, x12]
    ldr x9, =an_lab
    ldrb w14, [x9, x11]
    cmp w13, w14
    b.ne n2c_next
    add x21, x21, #1
n2c_next:
    add x11, x11, #1
    b n2c_loop
n2c_done:
    ldr x0, =msg_n2c
    bl puts
    mov x0, x21
    bl putu
    ldr x0, =msg_gnd
    bl puts
    mov x0, x22
    bl putu
    ldr x0, =msg_claim
    bl puts
    ldr x0, =claim_n
    ldr x1, [x0]
    mov x0, x1
    bl putu
    // 仍成立的"Ard 不足"认识：应当为 0，说明缺口已被判定迁入 N
    ldr x9, =an_n
    ldr x10, [x9]
    mov x21, #0
    mov x11, #0
short_loop:
    cmp x11, x10
    b.hs short_done
    ldr x9, =an_kind
    ldrb w12, [x9, x11]
    cmp w12, #1
    b.ne short_next
    ldr x9, =an_active
    ldrb w12, [x9, x11]
    cbz w12, short_next
    add x21, x21, #1
short_next:
    add x11, x11, #1
    b short_loop
short_done:
    ldr x0, =msg_short
    bl puts
    mov x0, x21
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
    ldr x0, =newline
    bl puts
    // ---- 新判定层演示：Ard 内字节比对 ----
    // t=0 陌生 → 缺口；t=1 同一份数据 → 匹配并关闭缺口；t=2 另一种 → 新缺口
    ldr x0, =unit_a
    mov x1, #16
    mov w2, #1
    mov w3, #0
    bl ard_judge
    mov w0, #1
    mov w1, #1
    mov w2, #0
    mov w3, #0
    bl r_rec

    ldr x0, =unit_a
    mov x1, #16
    mov w2, #1
    mov w3, #1
    bl ard_judge
    mov w0, #2
    mov w1, #1
    mov w2, #0
    mov w3, #1
    bl r_rec

    ldr x0, =unit_b
    mov x1, #16
    mov w2, #1
    mov w3, #2
    bl ard_judge
    mov w0, #1
    mov w1, #2
    mov w2, #0
    mov w3, #2
    bl r_rec

    // 跨区映射：t=0 的画面与声音
    ldr x0, =audio_s
    mov x1, #8
    mov w2, #0
    mov w3, #0
    bl ard2_add
    mov w11, w0
    ldr x0, =unit_a
    mov x1, #16
    mov w2, #1
    mov w3, #0
    bl ard2_add
    mov w1, w11
    mov w2, #0
    bl xlink

    ldr x0, =msg_judge
    bl puts
    ldr x9, =a_idx_n
    ldr x0, [x9]
    bl putu
    ldr x0, =msg_n2
    bl puts
    ldr x9, =n_idx_n
    ldr x0, [x9]
    bl putu
    ldr x0, =msg_gap
    bl puts
    ldr x9, =gap_n
    ldr x0, [x9]
    bl putu
    ldr x0, =msg_closed
    bl puts
    ldr x9, =gap_closed
    ldr x0, [x9]
    bl putu
    ldr x0, =msg_x
    bl puts
    ldr x9, =idx_n
    ldr x10, [x9]
    mov x11, #0
    mov x12, #0
1:  cmp x12, x10
    b.hs 2f
    ldr x9, =idx_kind
    ldrb w13, [x9, x12]
    cmp w13, #2
    b.ne 3f
    add x11, x11, #1
3:  add x12, x12, #1
    b 1b
2:  mov x0, x11
    bl putu
    // R 区条目数
    ldr x9, =ard2_n
    ldr x10, [x9]
    mov x11, #0
    mov x12, #0
7:  cmp x12, x10
    b.hs 8f
    ldr x9, =ard2_zone
    ldrb w13, [x9, x12]
    cmp w13, #6
    b.ne 9f
    add x11, x11, #1
9:  add x12, x12, #1
    b 7b
8:  ldr x0, =msg_rec
    bl puts
    mov x0, x11
    bl putu
    // 索引标签：第一条索引的标签（FNV-1a over 它的从）
    mov x0, #0
    bl idx_label
    mov x0, x0
    ldr x9, =lab0
    str x0, [x9]
    ldr x0, =msg_lab
    bl puts
    ldr x9, =lab0
    ldr x0, [x9]
    bl putu
    ldr x0, =msg_rew
    bl puts
    ldr x9, =rew_total
    ldr x0, [x9]
    bl puti
    ldr x0, =newline
    bl puts

    // ---- M 区映射与提方法 ----
    // t=0: 11,12,13 带 M1
    ldr x0, =u11
    mov x1, #4
    mov w2, #1
    mov w3, #10
    bl ard2_add
    mov w19, w0
    ldr x0, =u12
    mov x1, #4
    mov w2, #1
    mov w3, #10
    bl ard2_add
    ldr x0, =u13
    mov x1, #4
    mov w2, #1
    mov w3, #10
    bl ard2_add
    ldr x0, =m_act1
    mov x1, #4
    mov w2, #2
    mov w3, #10
    bl ard2_add
    mov w21, w0
    mov w0, w19
    mov w1, w21
    mov w2, #10
    bl m_link

    // t=1: 11,12,14 带 M2
    ldr x0, =u11
    mov x1, #4
    mov w2, #1
    mov w3, #11
    bl ard2_add
    mov w19, w0
    ldr x0, =u12
    mov x1, #4
    mov w2, #1
    mov w3, #11
    bl ard2_add
    ldr x0, =u14
    mov x1, #4
    mov w2, #1
    mov w3, #11
    bl ard2_add
    ldr x0, =m_act2
    mov x1, #4
    mov w2, #2
    mov w3, #11
    bl ard2_add
    mov w22, w0
    mov w0, w19
    mov w1, w22
    mov w2, #11
    bl m_link

    // t=2: 问题 11,12,13,15
    ldr x0, =u11
    mov x1, #4
    mov w2, #1
    mov w3, #12
    bl ard2_add
    ldr x0, =u12
    mov x1, #4
    mov w2, #1
    mov w3, #12
    bl ard2_add
    ldr x0, =u13
    mov x1, #4
    mov w2, #1
    mov w3, #12
    bl ard2_add
    ldr x0, =u15
    mov x1, #4
    mov w2, #1
    mov w3, #12
    bl ard2_add

    // 提方法
    mov w0, #12
    mov w1, #1
    bl propose_methods
    mov x19, x0
    mov w20, w1
    mov w21, w2

    ldr x0, =msg_meth
    bl puts
    mov x0, x19
    bl putu
    ldr x0, =msg_top
    bl puts
    mov x0, x20
    bl putu
    ldr x0, =msg_sim
    bl puts
    mov x0, x21
    bl putu
    ldr x0, =newline
    bl puts
    // 调试：像素 (1,1) 的 gx/gy
    ldr x19, =synth_frame
    add x20, x19, #17           // idx = 1*16+1
    ldrb w0, [x20, #1]
    ldrb w1, [x20, #-1]
    sub w21, w0, w1             // gx
    ldrb w2, [x20, #16]
    ldrb w3, [x20, #-16]
    sub w22, w2, w3             // gy
    ldr x0, =msg_g
    bl puts
    mov x0, x21
    bl puti
    ldr x0, =msg_comma
    bl puts
    mov x0, x22
    bl puti
    ldr x0, =newline
    bl puts

    // ---- 向量场单元编码：水平斜坡 vs 垂直斜坡 ----
    ldr x0, =hramp
    ldr x1, =unit_buf
    bl encode_units
    ldr x0, =msg_h
    bl puts
    ldr x9, =unit_buf
    ldrb w0, [x9, #5]
    bl putu
    ldr x0, =newline
    bl puts

    ldr x0, =vramp
    ldr x1, =unit_buf
    bl encode_units
    ldr x0, =msg_v
    bl puts
    ldr x9, =unit_buf
    ldrb w0, [x9, #5]
    bl putu
    ldr x0, =newline
    bl puts

    ldr x0, =synth_frame
    ldr x1, =unit_buf
    bl encode_units
    // 对 192 字节算 FNV
    ldr w8, =0x811C9DC5
    ldr w9, =16777619
    ldr x10, =unit_buf
    mov x11, #192
1:  cbz x11, 2f
    ldrb w12, [x10], #1
    eor w8, w8, w12
    mul w8, w8, w9
    sub x11, x11, #1
    b 1b
2:  ldr x0, =msg_units
    bl puts
    mov x0, x8
    bl putu
    ldr x0, =newline
    bl puts

    ldr x0, =msg_done
    bl puts

    ldp x29, x30, [sp], #16
    ret

.section .rodata
msg_u:      .asciz "SparkOS S4-U (unified runtime)\n"
msg_method: .asciz "S4-U method="
msg_mscore: .asciz " score="
msg_mof:    .asciz " candidates="
msg_sensor: .asciz "S4-U sensor="
msg_cmd:    .asciz " cmd="
msg_whole:  .asciz "S4-U whole A=W"
msg_active: .asciz "S4-U active final="
msg_steps:  .asciz " steps="
msg_clamp:  .asciz "S4-U safety clamp="
msg_report: .asciz "S4-U A="
msg_n:      .asciz " N="
msg_n2c:    .asciz " N2C="
msg_sep2:   .asciz ","
msg_gnd:    .asciz " GND="
msg_claim:  .asciz " CLAIM="
msg_short:  .asciz " SHORT="
msg_r:      .asciz " R="
msg_ard:    .asciz " ARD="
msg_done:   .asciz "S4-U done\n"
msg_units:  .asciz "S4-U UNITS="
msg_h:      .asciz "S4-U HRAMP="
msg_v:      .asciz "S4-U VRAMP="
hramp:
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
    .byte 0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220, 240, 4, 24, 44
vramp:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20
    .byte 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40
    .byte 60, 60, 60, 60, 60, 60, 60, 60, 60, 60, 60, 60, 60, 60, 60, 60
    .byte 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80
    .byte 100, 100, 100, 100, 100, 100, 100, 100, 100, 100, 100, 100, 100, 100, 100, 100
    .byte 120, 120, 120, 120, 120, 120, 120, 120, 120, 120, 120, 120, 120, 120, 120, 120
    .byte 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140
    .byte 160, 160, 160, 160, 160, 160, 160, 160, 160, 160, 160, 160, 160, 160, 160, 160
    .byte 180, 180, 180, 180, 180, 180, 180, 180, 180, 180, 180, 180, 180, 180, 180, 180
    .byte 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200
    .byte 220, 220, 220, 220, 220, 220, 220, 220, 220, 220, 220, 220, 220, 220, 220, 220
msg_comma:  .asciz ","
msg_g:      .asciz "S4-U GXGY="
synth_frame:
    .byte 7, 20, 33, 46, 59, 72, 85, 98, 111, 124, 137, 150, 163, 176, 189, 202
    .byte 36, 49, 62, 75, 88, 101, 114, 127, 140, 153, 166, 179, 192, 205, 218, 231
    .byte 65, 78, 91, 104, 117, 130, 143, 156, 169, 182, 195, 208, 221, 234, 247, 4
    .byte 94, 107, 120, 133, 146, 159, 172, 185, 198, 211, 224, 237, 250, 7, 20, 33
    .byte 123, 136, 149, 162, 175, 188, 201, 214, 227, 240, 253, 10, 23, 36, 49, 62
    .byte 152, 165, 178, 191, 204, 217, 230, 243, 0, 13, 26, 39, 52, 65, 78, 91
    .byte 181, 194, 207, 220, 233, 246, 3, 16, 29, 42, 55, 68, 81, 94, 107, 120
    .byte 210, 223, 236, 249, 6, 19, 32, 45, 58, 71, 84, 97, 110, 123, 136, 149
    .byte 239, 252, 9, 22, 35, 48, 61, 74, 87, 100, 113, 126, 139, 152, 165, 178
    .byte 12, 25, 38, 51, 64, 77, 90, 103, 116, 129, 142, 155, 168, 181, 194, 207
    .byte 41, 54, 67, 80, 93, 106, 119, 132, 145, 158, 171, 184, 197, 210, 223, 236
    .byte 70, 83, 96, 109, 122, 135, 148, 161, 174, 187, 200, 213, 226, 239, 252, 9
msg_judge:  .asciz "S4-U judge A="
msg_n2:     .asciz " N="
msg_gap:    .asciz " GAP="
msg_closed: .asciz " CLOSED="
msg_x:      .asciz " X="
msg_rec:    .asciz " REC="
msg_dbg2:   .asciz "|"
msg_meth:   .asciz "S4-U METH="
msg_top:    .asciz " TOP="
msg_sim:    .asciz " SIM="
u11:        .fill 4, 1, 0x11
u12:        .fill 4, 1, 0x12
u13:        .fill 4, 1, 0x13
u14:        .fill 4, 1, 0x14
u15:        .fill 4, 1, 0x15
m_act1:     .fill 4, 1, 0xa1
m_act2:     .fill 4, 1, 0xa2
msg_lab:    .asciz " LAB="
msg_rew:    .asciz " REW="
unit_a:     .fill 16, 1, 0x11
unit_b:     .fill 16, 1, 0x22
audio_s:    .fill 8, 1, 0x33

.section .rodata
.align 2
.section .bss
.align 3
lab0:       .skip 8
unit_buf:   .skip 192
method_score: .skip 24
method_node:  .skip 24
method_ground: .skip 24
method_role:  .skip 8
