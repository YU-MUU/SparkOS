// SparkOS S3: whole binding and active observation in the single image.
.section .text
.global s3_demo

// x0 = 8x8 image pointer
// stores whole_minx/maxy/area/center/label
.global whole_bind
whole_bind:
    stp x29, x30, [sp, #-16]!
    mov x9, #255
    ldr x10, =whole_minx
    strb w9, [x10]
    strb w9, [x10, #1]
    mov w9, #0
    ldr x10, =whole_maxx
    strb w9, [x10]
    strb w9, [x10, #1]
    ldr x10, =whole_area
    strh w9, [x10]
    ldr x10, =whole_sumx
    strh w9, [x10]
    ldr x10, =whole_sumy
    strh w9, [x10]
    mov x9, #0
    mov x10, #0
.row:
    cmp x10, #8
    b.hs .scan_done
    mov x11, #0
.col:
    cmp x11, #8
    b.hs .next_row
    mov x12, x10
    lsl x12, x12, #3
    add x12, x12, x11
    ldrb w13, [x0, x12]
    cmp w13, #100
    b.lo .skip
    ldr x12, =whole_area
    ldrh w13, [x12]
    add w13, w13, #1
    strh w13, [x12]
    ldr x12, =whole_sumx
    ldrh w13, [x12]
    add w13, w13, w11
    strh w13, [x12]
    ldr x12, =whole_sumy
    ldrh w13, [x12]
    add w13, w13, w10
    strh w13, [x12]
    ldr x12, =whole_minx
    ldrb w13, [x12]
    cmp w11, w13
    b.hs .mx
    strb w11, [x12]
.mx:
    ldr x12, =whole_maxx
    ldrb w13, [x12]
    cmp w11, w13
    b.ls .my
    strb w11, [x12]
.my:
    ldr x12, =whole_miny
    ldrb w13, [x12]
    cmp w10, w13
    b.hs .my2
    strb w10, [x12]
.my2:
    ldr x12, =whole_maxy
    ldrb w13, [x12]
    cmp w10, w13
    b.ls .skip
    strb w10, [x12]
.skip:
    add x11, x11, #1
    b .col
.next_row:
    add x10, x10, #1
    b .row
.scan_done:
    ldr x9, =whole_area
    ldrh w10, [x9]
    cbz w10, .none
    ldr x9, =whole_sumx
    ldrh w11, [x9]
    udiv w11, w11, w10
    ldr x9, =whole_cx
    strb w11, [x9]
    ldr x9, =whole_sumy
    ldrh w11, [x9]
    udiv w11, w11, w10
    ldr x9, =whole_cy
    strb w11, [x9]
    // W1=(16,3,3), W2=(9,5,5); distance
    ldr x9, =whole_area
    ldrh w10, [x9]
    ldr x9, =whole_cx
    ldrb w11, [x9]
    ldr x9, =whole_cy
    ldrb w12, [x9]
    // W1 distance
    mov w13, #16
    sub w13, w13, w10
    cmp w13, #0
    cneg w13, w13, mi
    mov w14, #3
    sub w14, w14, w11
    cmp w14, #0
    cneg w14, w14, mi
    add w13, w13, w14
    mov w14, #3
    sub w14, w14, w12
    cmp w14, #0
    cneg w14, w14, mi
    add w13, w13, w14
    mov w15, w13
    // W2 distance
    mov w13, #9
    sub w13, w13, w10
    cmp w13, #0
    cneg w13, w13, mi
    mov w14, #5
    sub w14, w14, w11
    cmp w14, #0
    cneg w14, w14, mi
    add w13, w13, w14
    mov w14, #5
    sub w14, w14, w12
    cmp w14, #0
    cneg w14, w14, mi
    add w13, w13, w14
    // choose
    cmp w15, w13
    b.hi .w2
    mov w14, #'1'
    b .set_label
.w2:
    mov w14, #'2'
.set_label:
    cmp w15, #4
    b.hi .w2check
    b .label_ok
.w2check:
    cmp w13, #4
    b.hi .none
.label_ok:
    ldr x9, =whole_label
    strb w14, [x9]
    mov x0, x14
    ldp x29, x30, [sp], #16
    ret
.none:
    ldr x9, =whole_label
    mov w14, #0
    strb w14, [x9]
    mov x0, #0
    ldp x29, x30, [sp], #16
    ret

// S3 demo
s3_demo:
    stp x29, x30, [sp, #-16]!
    ldr x0, =msg_s3
    bl puts
    ldr x0, =frames + 6*64
    bl whole_bind
    // print whole
    ldr x0, =msg_whole_box
    bl puts
    ldr x0, =whole_minx
    ldrb w1, [x0]
    mov x0, x1
    bl putu
    mov w0, #','
    bl putc
    ldr x0, =whole_miny
    ldrb w1, [x0]
    mov x0, x1
    bl putu
    mov w0, #','
    bl putc
    ldr x0, =whole_maxx
    ldrb w1, [x0]
    mov x0, x1
    bl putu
    mov w0, #','
    bl putc
    ldr x0, =whole_maxy
    ldrb w1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_whole_area
    bl puts
    ldr x0, =whole_area
    ldrh w1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_whole_center
    bl puts
    ldr x0, =whole_cx
    ldrb w1, [x0]
    mov x0, x1
    bl putu
    mov w0, #','
    bl putc
    ldr x0, =whole_cy
    ldrb w1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_whole_a
    bl puts
    ldr x0, =whole_label
    ldrb w1, [x0]
    mov x0, x1
    bl putc
    ldr x0, =newline
    bl puts

    // active observation
    mov x20, #2
    mov x21, #0
    ldr x9, =occ
    ldrb w10, [x9, x20]
1:  cmp w10, #20
    b.ls 5f
    // scan forward for lower occlusion
    mov x11, x20
2:  cmp x11, #7
    b.hs 3f
    add x11, x11, #1
    ldrb w12, [x9, x11]
    cmp w12, w10
    b.lo 4f
    b 2b
3:  // scan backward
    mov x11, x20
2:  cmp x11, #0
    b.eq 5f
    sub x11, x11, #1
    ldrb w12, [x9, x11]
    cmp w12, w10
    b.lo 4f
    b 2b
4:  mov x20, x11
    mov w10, w12
    add x21, x21, #1
    b 1b
5:
    ldr x0, =msg_active
    bl puts
    mov x0, #2
    bl putu
    ldr x0, =msg_active_to
    bl puts
    mov x0, x20
    bl putu
    ldr x0, =msg_steps
    bl puts
    mov x0, x21
    bl putu
    ldr x0, =msg_status_a
    bl puts
    ldr x0, =newline
    bl puts

    // 判定失败先登记缺口，再补数据
    mov x0, #50
    mov x1, #50
    mov w2, #1              // F 区
    bl an_observe
    mov x23, x1             // 缺口 id 由判定返回
    // Ard frame + UQ resolve
    ldr x0, =frames + 6*64
    mov x1, #64
    mov w2, #2
    mov w3, #1              // F 区
    bl ard_add
    mov x22, x0
    mov w0, #1
    mov x1, x23
    mov w2, #0
    bl r_add
    // 同一处复判，缺口由判定关闭
    mov x0, #50
    mov x1, #50
    mov w2, #1
    bl an_observe
    ldr x0, =msg_raw
    bl puts
    mov x0, x22
    bl putu
    ldr x0, =newline
    bl puts
    ldr x0, =msg_s3_done
    bl puts
    ldp x29, x30, [sp], #16
    ret

.section .rodata
msg_s3:        .asciz "SparkOS S3 (whole/active)\n"
msg_whole_box: .asciz "S3 whole box="
msg_whole_area:.asciz " area="
msg_whole_center:.asciz " center="
msg_whole_a:   .asciz " A=W"
msg_active:    .asciz "S3 active start="
msg_active_to: .asciz " final="
msg_steps:     .asciz " steps="
msg_status_a:  .asciz " status=A"
msg_raw:       .asciz "S3 raw="
msg_s3_done:   .asciz "S3 done\n"

.global occ
occ:        .byte 43,45,43,36,31,31,19,19
.global frames
frames:
    .byte 0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0
    .byte 0,0,200,200,200,200,0,0
    .byte 0,0,200,200,200,200,0,0
    .byte 0,0,200,200,200,200,0,0
    .byte 0,0,200,200,200,200,0,0
    .byte 0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0
    // duplicate 7 more frames with same visible object for S3 slice
    .rept 7
    .byte 0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0
    .byte 0,0,200,200,200,200,0,0
    .byte 0,0,200,200,200,200,0,0
    .byte 0,0,200,200,200,200,0,0
    .byte 0,0,200,200,200,200,0,0
    .byte 0,0,0,0,0,0,0,0
    .byte 0,0,0,0,0,0,0,0
    .endr

.section .bss
.align 3
whole_minx: .skip 1
whole_miny: .skip 1
whole_maxx: .skip 1
whole_maxy: .skip 1
whole_area: .skip 2
whole_sumx: .skip 2
whole_sumy: .skip 2
whole_cx:   .skip 1
whole_cy:   .skip 1
.global whole_label
whole_label: .skip 1
