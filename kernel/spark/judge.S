// SparkOS：按基础规则重写的判定层（Ard 内字节比对 + 索引 + 缺口 + R 区）。
//
// 规则：
//   匹配   在 Ard 区内按字节完全相等，不在 A 区比 key
//   缺口   判定失败 → A 区里一条肯定认识（kind=1），不是独立区
//   索引   匹配成功只加索引（A / N / X），不移动原始数据
//   R      第七个区，记录整条带内部时间写进 Ard，只被索引一次
//   奖惩   resolution +2 / contradiction −1；A 区不绑定奖励

.equ ARD2_MAX,   32
.equ ARD2_POOL,  8192
.equ IDX_MAX,    64
.equ ZONE_R,     6

// ---------------------------------------------------------------- 工具
// x0=ptr1, x1=ptr2, x2=len -> x0=1 相等 / 0 不等
.global mem_eq
mem_eq:
1:  cbz x2, 3f
    ldrb w3, [x0], #1
    ldrb w4, [x1], #1
    cmp w3, w4
    b.ne 2f
    sub x2, x2, #1
    b 1b
2:  mov x0, #0
    ret
3:  mov x0, #1
    ret

// ---------------------------------------------------------------- Ard 区
// x0=ptr, x1=len, w2=zone, w3=t -> x0=raw id(1-based) / 0
.global ard2_add
ard2_add:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    stp x21, x22, [sp, #-16]!
    stp x23, x24, [sp, #-16]!
    mov x19, x0                 // ptr
    mov x20, x1                 // len
    mov w21, w2                 // zone
    mov w22, w3                 // t

    ldr x9, =ard2_n
    ldr x23, [x9]               // n
    mov x24, #0                 // i
1:  cmp x24, x23
    b.hs 4f
    // zone == ?
    ldr x9, =ard2_zone
    ldrb w10, [x9, x24]
    cmp w10, w21
    b.ne 3f
    // len == ?
    ldr x9, =ard2_len
    ldrh w10, [x9, x24, lsl #1]
    cmp w10, w20
    b.ne 3f
    // t == ?（同一份数据不同时刻是不同的原始数据）
    ldr x9, =ard2_t
    ldrh w10, [x9, x24, lsl #1]
    cmp w10, w22
    b.ne 3f
    // bytes == ?
    ldr x9, =ard2_off
    ldrh w10, [x9, x24, lsl #1]
    ldr x9, =ard2_pool
    add x0, x9, x10
    mov x1, x19
    mov x2, x20
    bl mem_eq
    cbz x0, 3f
    add x0, x24, #1
    b 9f
3:  add x24, x24, #1
    b 1b

4:  // 新记录
    cmp x23, #ARD2_MAX
    b.hs 8f
    ldr x9, =ard2_used
    ldr x10, [x9]
    add x11, x10, x20
    cmp x11, #ARD2_POOL
    b.hi 8f
    str x11, [x9]
    ldr x9, =ard2_off
    strh w10, [x9, x23, lsl #1]
    ldr x9, =ard2_len
    strh w20, [x9, x23, lsl #1]
    ldr x9, =ard2_zone
    strb w21, [x9, x23]
    ldr x9, =ard2_t
    strh w22, [x9, x23, lsl #1]
    ldr x9, =ard2_pool
    add x12, x9, x10
    mov x13, x19
    mov x14, x20
5:  cbz x14, 6f
    ldrb w15, [x13], #1
    strb w15, [x12], #1
    sub x14, x14, #1
    b 5b
6:  // 存哈希（FNV-1a over 字节 + 区）
    ldr w8, =0x811C9DC5
    ldr w9, =16777619
    mov x13, x19
    mov x14, x20
61: cbz x14, 62f
    ldrb w15, [x13], #1
    eor w8, w8, w15
    mul w8, w8, w9
    sub x14, x14, #1
    b 61b
62: eor w8, w8, w21
    mul w8, w8, w9
    ldr x9, =ard2_h
    str w8, [x9, x23, lsl #2]
    ldr x9, =ard2_n
    add x23, x23, #1
    str x23, [x9]
    mov x0, x23
    b 9f
8:  mov x0, #0
9:  ldp x23, x24, [sp], #16
    ldp x21, x22, [sp], #16
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// x0=ptr, x1=len, w2=zone, w3=skip id -> x0=匹配到的 raw id / 0
.global ard2_find
ard2_find:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    stp x21, x22, [sp, #-16]!
    stp x23, x24, [sp, #-16]!
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    // 先算目标哈希
    ldr w8, =0x811C9DC5
    ldr w9, =16777619
    mov x13, x19
    mov x14, x20
7:  cbz x14, 71f
    ldrb w15, [x13], #1
    eor w8, w8, w15
    mul w8, w8, w9
    sub x14, x14, #1
    b 7b
71: eor w8, w8, w21
    mul w8, w8, w9
    ldr x9, =ard2_n
    ldr x23, [x9]
    mov x24, #0
1:  cmp x24, x23
    b.hs 8f
    add w10, w24, #1
    cmp w10, w22
    b.eq 3f
    // 哈希不同直接跳过
    ldr x9, =ard2_h
    ldr w10, [x9, x24, lsl #2]
    cmp w10, w8
    b.ne 3f
    ldr x9, =ard2_zone
    ldrb w10, [x9, x24]
    cmp w10, w21
    b.ne 3f
    ldr x9, =ard2_len
    ldrh w10, [x9, x24, lsl #1]
    cmp w10, w20
    b.ne 3f
    ldr x9, =ard2_off
    ldrh w10, [x9, x24, lsl #1]
    ldr x9, =ard2_pool
    add x0, x9, x10
    mov x1, x19
    mov x2, x20
    bl mem_eq
    cbz x0, 3f
    add x0, x24, #1
    b 9f
3:  add x24, x24, #1
    b 1b
8:  mov x0, #0
9:  ldp x23, x24, [sp], #16
    ldp x21, x22, [sp], #16
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// ---------------------------------------------------------------- 索引
// w0=kind(0=A 1=N 2=X), w1=raw id, w2=t, w3=第二个 raw（X 用）-> x0=1/0
.global idx_add
idx_add:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr x9, =idx_n
    ldr x10, [x9]
    cmp x10, #IDX_MAX
    b.hs 8f
    ldr x9, =idx_kind
    strb w19, [x9, x10]
    ldr x9, =idx_raw
    strb w20, [x9, x10]
    ldr x9, =idx_raw2
    strb w22, [x9, x10]
    ldr x9, =idx_t
    strh w21, [x9, x10, lsl #1]
    ldr x9, =idx_gap
    mov w11, #0
    strb w11, [x9, x10]
    add x10, x10, #1
    ldr x9, =idx_n
    str x10, [x9]
    mov x0, #1
    b 9f
8:  mov x0, #0
9:  ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// w0=raw id, w1=kind -> x0=1 有 / 0 没有
.global idx_has
idx_has:
    ldr x9, =idx_n
    ldr x10, [x9]
    mov x11, #0
1:  cmp x11, x10
    b.hs 8f
    ldr x9, =idx_raw
    ldrb w12, [x9, x11]
    cmp w12, w0
    b.ne 3f
    ldr x9, =idx_kind
    ldrb w12, [x9, x11]
    cmp w12, w1
    b.ne 3f
    mov x0, #1
    ret
3:  add x11, x11, #1
    b 1b
8:  mov x0, #0
    ret

// w0=raw id -> x0=1 它被缺口认识索引着 / 0
.global idx_gap_of
idx_gap_of:
    ldr x9, =idx_n
    ldr x10, [x9]
    mov x11, #0
1:  cmp x11, x10
    b.hs 8f
    ldr x9, =idx_raw
    ldrb w12, [x9, x11]
    cmp w12, w0
    b.ne 3f
    ldr x9, =idx_gap
    ldrb w12, [x9, x11]
    cbz w12, 3f
    mov x0, #1
    ret
3:  add x11, x11, #1
    b 1b
8:  mov x0, #0
    ret

// ---------------------------------------------------------------- 标签
// 一条索引是它所有从的属：标签 = 所有目标原始数据的 FNV-1a
// w0=索引序号 -> x0=32 位标签
.global idx_label
idx_label:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    stp x21, x22, [sp, #-16]!
    stp x23, x24, [sp, #-16]!
    mov x19, x0
    ldr w8, =0x811C9DC5          // FNV offset
    ldr w9, =16777619            // FNV prime
    ldr x10, =idx_raw
    ldrb w20, [x10, x19]         // target 1
    cbz w20, 6f
    mov x21, #0                  // 目标序号 0
1:  // 取 target 的 off/len
    add x22, x20, #0
    sub x22, x22, #1             // 0-based
    ldr x10, =ard2_off
    ldrh w23, [x10, x22, lsl #1]
    ldr x10, =ard2_len
    ldrh w24, [x10, x22, lsl #1]
    ldr x10, =ard2_pool
    add x23, x10, x23            // ptr
2:  cbz x24, 4f
    ldrb w11, [x23], #1
    eor w8, w8, w11
    mul w8, w8, w9
    sub x24, x24, #1
    b 2b
4:  cbnz x21, 6f                 // 第二个目标处理完
    // 第二个目标（跨区映射用）
    ldr x10, =idx_kind
    ldrb w11, [x10, x19]
    cmp w11, #2
    b.ne 6f
    ldr x10, =idx_raw2
    ldrb w20, [x10, x19]
    cbz w20, 6f
    mov x21, #1
    b 1b
6:  ldr x10, =idx_lab
    str w8, [x10, x19, lsl #2]
    mov x0, x8
    ldp x23, x24, [sp], #16
    ldp x21, x22, [sp], #16
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// ---------------------------------------------------------------- A 表（缺口认识）
// w0=raw id, w1=zone -> x0=索引 or -1
.global gap_open
gap_open:
    stp x29, x30, [sp, #-16]!
    ldr x9, =an_n
    ldr x10, [x9]
    cmp x10, #8
    b.hs 8f
    ldr x9, =an_ground
    strb w0, [x9, x10]
    ldr x9, =an_zone
    strb w1, [x9, x10]
    ldr x9, =an_kind
    mov w11, #1
    strb w11, [x9, x10]
    ldr x9, =an_active
    strb w11, [x9, x10]
    add x10, x10, #1
    ldr x9, =an_n
    str x10, [x9]
    ldr x9, =gap_n
    ldr x11, [x9]
    add x11, x11, #1
    str x11, [x9]
    sub x0, x10, #1
    b 9f
8:  mov x0, #-1
9:  ldp x29, x30, [sp], #16
    ret

// w0=raw id -> x0=1 关闭了一条缺口 / 0
.global gap_close
gap_close:
    stp x29, x30, [sp, #-16]!
    ldr x9, =an_n
    ldr x10, [x9]
    mov x11, #0
1:  cmp x11, x10
    b.hs 8f
    ldr x9, =an_kind
    ldrb w12, [x9, x11]
    cmp w12, #1
    b.ne 3f
    ldr x9, =an_ground
    ldrb w12, [x9, x11]
    cmp w12, w0
    b.ne 3f
    ldr x9, =an_active
    ldrb w12, [x9, x11]
    cbz w12, 3f
    mov w12, #0
    strb w12, [x9, x11]
    ldr x9, =gap_closed
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    mov x0, #1
    b 9f
3:  add x11, x11, #1
    b 1b
8:  mov x0, #0
9:  ldp x29, x30, [sp], #16
    ret

// ---------------------------------------------------------------- 判定
// x0=ptr, x1=len, w2=zone, w3=t -> x0=0 匹配 / 1 缺口
.global ard_judge
ard_judge:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    stp x21, x22, [sp, #-16]!
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3

    // 入区
    bl ard2_add
    mov w23, w0                 // rid
    cbz w23, 8f

    // 找同区同字节的其它记录
    mov x0, x19
    mov x1, x20
    mov w2, w21
    mov w3, w23
    bl ard2_find
    mov w24, w0
    cbz w24, miss

    // 命中：分类。先看 A（含裸 Ard），再看 N
    mov w0, w24
    mov w1, #0                  // A
    bl idx_has
    cbnz x0, hit_a
    mov w0, w24
    mov w1, #1                  // N
    bl idx_has
    cbnz x0, hit_n

hit_a:
    mov w0, #0                  // A
    mov w1, w24
    mov w2, w22
    mov w3, #0
    bl idx_add
    ldr x9, =a_idx_n
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    // 如果它是缺口索引的原始数据 → 关闭缺口，resolution +2
    mov w0, w24
    bl idx_gap_of
    cbz x0, ok
    mov w0, w24
    bl gap_close
    cbz x0, ok
    ldr x9, =rew_total
    ldr x10, [x9]
    add x10, x10, #2
    str x10, [x9]
    b ok

hit_n:
    mov w0, #1
    mov w1, w24
    mov w2, w22
    mov w3, #0
    bl idx_add
    ldr x9, =n_idx_n
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    b ok

miss:
    // 比对失败：记一条 N 索引
    mov w0, #1
    mov w1, w23
    mov w2, w22
    mov w3, #0
    bl idx_add
    ldr x9, =n_idx_n
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    // 缺口：A 区里一条肯定认识
    mov w0, w23
    mov w1, w21
    bl gap_open
    // 缺口认识对它索引的那份原始数据加一条 A 索引，并标记来源
    mov w0, #0
    mov w1, w23
    mov w2, w22
    mov w3, #0
    bl idx_add
    ldr x9, =idx_n
    ldr x10, [x9]
    sub x10, x10, #1
    ldr x9, =idx_gap
    mov w11, #1
    strb w11, [x9, x10]
    // contradiction −1
    ldr x9, =rew_total
    ldr x10, [x9]
    sub x10, x10, #1
    str x10, [x9]
    mov x0, #1
    b 9f

ok: mov x0, #0
    b 9f
8:  mov x0, #1
9:  ldp x21, x22, [sp], #16
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// ---------------------------------------------------------------- R 记录进 Ard
// w0=kind, w1=ref, w2=value, w3=t -> x0=1/0
.global r_rec
r_rec:
    stp x29, x30, [sp, #-16]!
    sub sp, sp, #16
    strb w0, [sp]
    strb w1, [sp, #1]
    strb w2, [sp, #2]
    strh w3, [sp, #4]
    strb wzr, [sp, #6]
    mov x0, sp
    mov x1, #8
    mov w2, #ZONE_R
    mov w3, w3
    bl ard2_add
    add sp, sp, #16
    ldp x29, x30, [sp], #16
    ret

// ---------------------------------------------------------------- 跨区映射
// w0=raw f, w1=raw s, w2=t -> x0=1/0
.global xlink
xlink:
    cbz w0, 8f
    cbz w1, 8f
    mov w3, w1
    mov w1, w0
    mov w0, #2
    b idx_add
8:  mov x0, #0
    ret

// ---------------------------------------------------------------- 数据
.section .bss
.align 3
.global ard2_n
ard2_n:      .skip 8
.global ard2_used
ard2_used:   .skip 8
.global ard2_off
ard2_off:    .skip 64
.global ard2_len
ard2_len:    .skip 64
.global ard2_zone
ard2_zone:   .skip 32
.global ard2_t
ard2_t:      .skip 64
ard2_h:      .skip 128
.global idx_n
idx_n:       .skip 8
.global idx_kind
idx_kind:    .skip 64
.global idx_raw
idx_raw:     .skip 64
.global idx_raw2
idx_raw2:    .skip 64
.global idx_t
idx_t:       .skip 128
.global idx_lab
idx_lab:     .skip 256
idx_gap:     .skip 64
.global a_idx_n
a_idx_n:     .skip 8
.global n_idx_n
n_idx_n:     .skip 8
.global gap_n
gap_n:       .skip 8
.global gap_closed
gap_closed:  .skip 8
.global rew_total
rew_total:   .skip 8
.align 3
m_n:         .skip 8
m_raw:       .skip 16
m_m:         .skip 16
m_t:         .skip 32
m_val:       .skip 64
ard2_pool:   .skip ARD2_POOL
eu_dbg:      .skip 8

.section .rodata
eu_gxy:      .asciz "EU gx="
eu_nl:       .asciz "\n"
.section .text
// ---------------------------------------------------------------- 向量场单元编码
// x0=16x12 灰度帧, x1=输出 192 字节（16 单元 × 12）
// 单元 = 4×3 像素的方向码；0=无梯度，1..4=方向档
.global encode_units
encode_units:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    stp x21, x22, [sp, #-16]!
    stp x23, x24, [sp, #-16]!
    mov x19, x0                 // frame
    mov x20, x1                 // out
    mov x21, #0                 // cell index 0..15
eu_cell:
    cmp x21, #16
    b.hs eu_done
    // cx = cell % 4, cy = cell / 4
    mov x9, #4
    udiv x10, x21, x9           // cy
    msub x11, x10, x9, x21      // cx
    mov x12, #0                 // sy
eu_sy:
    cmp x12, #3
    b.hs eu_next
    mov x13, #0                 // sx
eu_sx:
    cmp x13, #4
    b.hs eu_sy_next
    // x = cx*4+sx, y = cy*3+sy
    lsl x14, x11, #2
    add x14, x14, x13           // x
    mov x15, #3
    mul x15, x10, x15
    add x15, x15, x12           // y
    // 边界：x==0/15 或 y==0/11 → 0
    cbz x14, eu_zero
    cmp x14, #15
    b.eq eu_zero
    cbz x15, eu_zero
    cmp x15, #11
    b.eq eu_zero
    // 算梯度：gx = f(x+1)-f(x-1), gy = f(y+1)-f(y-1)
    lsl x16, x15, #4            // y*16
    add x16, x16, x14           // 索引
    add x17, x16, #1
    ldrb w0, [x19, x17]
    sub x17, x16, #1
    ldrb w1, [x19, x17]
    sub w2, w0, w1              // gx
    add x17, x16, #16
    ldrb w0, [x19, x17]
    sub x17, x16, #16
    ldrb w1, [x19, x17]
    sub w3, w0, w1              // gy
    // |gx|, |gy|
    mov w4, w2
    cmp w4, #0
    b.ge eu_ax1
    neg w4, w4
eu_ax1:
    mov w5, w3
    cmp w5, #0
    b.ge eu_ax2
    neg w5, w5
eu_ax2:
    add w6, w4, w5
    cmp w6, #4
    b.le eu_zero
    // |gy| > |gx| ?
    sub w6, w5, w4
    cmp w6, #0
    b.gt eu_gy
    cmp w2, #0
    b.lt eu_b0
    mov w6, #3
    b eu_store
eu_gy:
    cmp w3, #0
    b.le eu_b3
    mov w6, #2
    b eu_store
eu_b0:
    mov w6, #1
    b eu_store
eu_b3:
    mov w6, #4
    b eu_store
eu_zero:
    mov w6, #0
eu_store:
    // out[cell*12 + sy*4 + sx]
    mov x17, #12
    mul x17, x21, x17
    lsl x18, x12, #2
    add x17, x17, x18
    add x17, x17, x13
    strb w6, [x20, x17]
    add x13, x13, #1
    b eu_sx
eu_sy_next:
    add x12, x12, #1
    b eu_sy
eu_next:
    add x21, x21, #1
    b eu_cell
eu_done:
    ldp x23, x24, [sp], #16
    ldp x21, x22, [sp], #16
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// ---------------------------------------------------------------- M 区映射
// w0=数据 raw, w1=M 区 raw, w2=t -> x0=1/0
.global m_link
m_link:
    stp x29, x30, [sp, #-16]!
    ldr x9, =m_n
    ldr x10, [x9]
    cmp x10, #16
    b.hs 8f
    ldr x9, =m_raw
    strb w0, [x9, x10]
    ldr x9, =m_m
    strb w1, [x9, x10]
    ldr x9, =m_t
    strh w2, [x9, x10, lsl #1]
    ldr x9, =m_val
    str wzr, [x9, x10, lsl #2]
    add x10, x10, #1
    ldr x9, =m_n
    str x10, [x9]
    mov x0, #1
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #16
    ret

// w0=t_a, w1=t_b, w2=zone -> x0=相同单元数, x1=a 的数量, x2=b 的数量
.global units_stats
units_stats:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    stp x21, x22, [sp, #-16]!
    stp x23, x24, [sp, #-16]!
    stp x25, x26, [sp, #-16]!
    mov w19, w0
    mov w20, w1
    mov w21, w2
    ldr x9, =ard2_n
    ldr x22, [x9]
    mov x23, #0                 // na
    mov x24, #0                 // nb
    mov x25, #0                 // eq
    mov x26, #0                 // used
    // na
    mov x10, #0
ust1:
    cmp x10, x22
    b.hs ust2
    ldr x9, =ard2_zone
    ldrb w11, [x9, x10]
    cmp w11, w21
    b.ne ust1n
    ldr x9, =ard2_t
    ldrh w11, [x9, x10, lsl #1]
    cmp w11, w19
    b.ne ust1n
    add x23, x23, #1
ust1n:
    add x10, x10, #1
    b ust1
    // nb
ust2:
    mov x10, #0
ust2l:
    cmp x10, x22
    b.hs ust3
    ldr x9, =ard2_zone
    ldrb w11, [x9, x10]
    cmp w11, w21
    b.ne ust2n
    ldr x9, =ard2_t
    ldrh w11, [x9, x10, lsl #1]
    cmp w11, w20
    b.ne ust2n
    add x24, x24, #1
ust2n:
    add x10, x10, #1
    b ust2l
    // eq
ust3:
    mov x10, #0
ust3l:
    cmp x10, x22
    b.hs ust9
    ldr x9, =ard2_zone
    ldrb w11, [x9, x10]
    cmp w11, w21
    b.ne ust3n
    ldr x9, =ard2_t
    ldrh w11, [x9, x10, lsl #1]
    cmp w11, w19
    b.ne ust3n
    mov x11, #0
ust3j:
    cmp x11, x22
    b.hs ust3n
    ldr x9, =ard2_zone
    ldrb w12, [x9, x11]
    cmp w12, w21
    b.ne ust3jn
    ldr x9, =ard2_t
    ldrh w12, [x9, x11, lsl #1]
    cmp w12, w20
    b.ne ust3jn
    mov x9, #1
    lsl x9, x9, x11
    tst x26, x9
    b.ne ust3jn
    ldr x9, =ard2_off
    ldrh w0, [x9, x10, lsl #1]
    ldrh w1, [x9, x11, lsl #1]
    ldr x9, =ard2_len
    ldrh w2, [x9, x10, lsl #1]
    ldrh w3, [x9, x11, lsl #1]
    cmp w2, w3
    b.ne ust3jn
    ldr x9, =ard2_pool
    add x0, x9, x0
    add x1, x9, x1
    mov x2, x2
    bl mem_eq
    cbz x0, ust3jn
    mov x9, #1
    lsl x9, x9, x11
    orr x26, x26, x9
    add x25, x25, #1
    b ust3n
ust3jn:
    add x11, x11, #1
    b ust3j
ust3n:
    add x10, x10, #1
    b ust3l
ust9:
    mov x0, x25
    mov x1, x23
    mov x2, x24
    ldp x25, x26, [sp], #16
    ldp x23, x24, [sp], #16
    ldp x21, x22, [sp], #16
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret

// w0=问题时刻, w1=区 -> x0=方法数, x1=最高相似的那个 M raw, x2=相似度×100
.global propose_methods
propose_methods:
    stp x29, x30, [sp, #-16]!
    stp x19, x20, [sp, #-16]!
    stp x21, x22, [sp, #-16]!
    stp x23, x24, [sp, #-16]!
    stp x25, x26, [sp, #-16]!
    mov w19, w0
    mov w20, w1
    ldr x9, =m_n
    ldr x21, [x9]
    mov x23, #0                 // best sim
    mov x24, #0                 // best m raw
    mov x22, #0
pm1:
    cmp x22, x21
    b.hs pm4
    ldr x9, =m_raw
    ldrb w10, [x9, x22]
    cbz w10, pm3
    sub x10, x10, #1
    ldr x9, =ard2_t
    ldrh w11, [x9, x10, lsl #1]
    mov w0, w19
    mov w1, w11
    mov w2, w20
    bl units_stats
    mov x5, x0
    add x6, x1, x2
    sub x6, x6, x5
    cbz x6, pm3
    mov x7, #100
    mul x7, x7, x5
    udiv x7, x7, x6
    cmp x5, x2
    b.eq pm2
    cmp x7, x23
    b.ls pm3
pm2:
    mov x23, x7
    ldr x9, =m_m
    ldrb w24, [x9, x22]
pm3:
    add x22, x22, #1
    b pm1
pm4:
    mov x22, #0
    mov x25, #0
pm5:
    cmp x22, x21
    b.hs pm9
    ldr x9, =m_raw
    ldrb w10, [x9, x22]
    cbz w10, pm8
    sub x10, x10, #1
    ldr x9, =ard2_t
    ldrh w11, [x9, x10, lsl #1]
    mov w0, w19
    mov w1, w11
    mov w2, w20
    bl units_stats
    mov x5, x0
    cmp x5, x2
    beq pm6
    add x6, x1, x2
    sub x6, x6, x5
    cbz x6, pm8
    mov x7, #100
    mul x7, x7, x5
    udiv x7, x7, x6
    cmp x7, x23
    b.ne pm8
pm6:
    add x25, x25, #1
pm8:
    add x22, x22, #1
    b pm5
pm9:
    mov x0, x25
    mov x1, x24
    mov x2, x23
    ldp x25, x26, [sp], #16
    ldp x23, x24, [sp], #16
    ldp x21, x22, [sp], #16
    ldp x19, x20, [sp], #16
    ldp x29, x30, [sp], #16
    ret
