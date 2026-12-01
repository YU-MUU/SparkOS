// SparkOS S4: sensor/actuator queues + safety envelope (virtual devices).
.section .text
.global s4_demo

// signed print (x0)
.global puti
puti:
    stp x19, x30, [sp, #-16]!
    mov w19, w0
    tbnz w19, #31, 1f
    mov w0, w19
    bl putu
    b 2f
1:  mov w0, #'-'
    bl putc
    neg w0, w19
    bl putu
2:  ldp x19, x30, [sp], #16
    ret

// push sensor x0=value, x1=tick
.global sensor_push
sensor_push:
    stp x29, x30, [sp, #-16]!
    ldr x9, =sensor_count
    ldr x10, [x9]
    cmp x10, #8
    b.hs 1f
    ldr x11, =sensor_tail
    ldr x12, [x11]
    ldr x13, =sensor_val
    str w0, [x13, x12, lsl #2]
    ldr x13, =sensor_ts
    str x1, [x13, x12, lsl #3]
    add x12, x12, #1
    and x12, x12, #7
    str x12, [x11]
    add x10, x10, #1
    str x10, [x9]
    mov x0, #0
    b 2f
1:  mov x0, #-1
2:  ldp x29, x30, [sp], #16
    ret

// pop sensor -> x0 value, x1 tick, x2=1/0
.global sensor_pop
sensor_pop:
    stp x29, x30, [sp, #-16]!
    ldr x9, =sensor_count
    ldr x10, [x9]
    cbz x10, 1f
    ldr x11, =sensor_head
    ldr x12, [x11]
    ldr x13, =sensor_val
    ldr w0, [x13, x12, lsl #2]
    ldr x13, =sensor_ts
    ldr x1, [x13, x12, lsl #3]
    add x12, x12, #1
    and x12, x12, #7
    str x12, [x11]
    sub x10, x10, #1
    str x10, [x9]
    mov x2, #1
    b 2f
1:  mov x0, #0
    mov x1, #0
    mov x2, #0
2:  ldp x29, x30, [sp], #16
    ret

// submit actuator: x0=value, x1=deadline
.global actuator_submit
actuator_submit:
    stp x29, x30, [sp, #-16]!
    // safety envelope: [-100, 100]
    cmp w0, #100
    b.le 1f
    mov w0, #100
    ldr x9, =act_clamped
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    b 2f
1:  cmn w0, #100
    b.ge 2f
    mov w0, #-100
    ldr x9, =act_clamped
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
2:  ldr x9, =act_count
    ldr x10, [x9]
    cmp x10, #8
    b.hs 4f
    ldr x11, =act_tail
    ldr x12, [x11]
    ldr x13, =act_val
    str w0, [x13, x12, lsl #2]
    ldr x13, =act_deadline
    str x1, [x13, x12, lsl #3]
    add x12, x12, #1
    and x12, x12, #7
    str x12, [x11]
    add x10, x10, #1
    str x10, [x9]
    mov x0, #0
    b 5f
4:  mov x0, #-1
5:  ldp x29, x30, [sp], #16
    ret

// pop actuator -> x0 value, x1 deadline, x2 ok
.global actuator_pop
actuator_pop:
    stp x29, x30, [sp, #-16]!
    ldr x9, =act_count
    ldr x10, [x9]
    cbz x10, 1f
    ldr x11, =act_head
    ldr x12, [x11]
    ldr x13, =act_val
    ldr w0, [x13, x12, lsl #2]
    ldr x13, =act_deadline
    ldr x1, [x13, x12, lsl #3]
    add x12, x12, #1
    and x12, x12, #7
    str x12, [x11]
    sub x10, x10, #1
    str x10, [x9]
    mov x2, #1
    b 2f
1:  mov x0, #0
    mov x1, #0
    mov x2, #0
2:  ldp x29, x30, [sp], #16
    ret

s4_demo:
    stp x29, x30, [sp, #-16]!
    ldr x0, =msg_s4
    bl puts

    // sensor samples
    mov x0, #80
    mov x1, #1
    bl sensor_push
    mov x0, #60
    mov x1, #2
    bl sensor_push
    mov x0, #40
    mov x1, #3
    bl sensor_push
    mov x0, #20
    mov x1, #4
    bl sensor_push
    mov x0, #0
    mov x1, #5
    bl sensor_push
    ldr x0, =msg_sensor_n
    bl puts
    ldr x0, =sensor_count
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =newline
    bl puts

    // control loop: target 50, command = 50 - sensor
    mov x20, #0          // loop counter
    ldr x21, =s4_tick
3:  cmp x20, #5
    b.hs 6f
    bl sensor_pop
    cbz x2, 6f
    mov x22, x0
    mov x23, x1
    mov x0, #50
    sub x0, x0, x22
    mov x1, x23
    add x1, x1, #10
    bl actuator_submit
    // report
    ldr x0, =msg_sample
    bl puts
    mov x0, x22
    bl puti
    ldr x0, =msg_cmd
    bl puts
    mov x0, #50
    sub x0, x0, x22
    bl puti
    ldr x0, =newline
    bl puts
    ldr x9, =s4_tick
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    add x20, x20, #1
    b 3b
6:
    // over-limit command: 150 -> clamp 100
    mov x0, #150
    mov x1, #10
    bl actuator_submit
    ldr x0, =msg_clamp
    bl puts
    ldr x0, =act_clamped
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =newline
    bl puts

    // drain actuator + deadline check
    mov x20, #0
    mov x21, #0
7:  bl actuator_pop
    cbz x2, 8f
    ldr x9, =s4_tick
    ldr x10, [x9]
    cmp x10, x1
    b.hi 9f
    b 7b
9:  add x21, x21, #1
    b 7b
8:
    ldr x0, =msg_queue
    bl puts
    ldr x0, =sensor_count
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_act
    bl puts
    ldr x0, =act_count
    ldr x1, [x0]
    mov x0, x1
    bl putu
    ldr x0, =msg_miss
    bl puts
    mov x0, x21
    bl putu
    ldr x0, =newline
    bl puts
    ldr x0, =msg_s4_done
    bl puts
    ldp x29, x30, [sp], #16
    ret

.section .rodata
msg_s4:      .asciz "SparkOS S4 (sensor/actuator)\n"
msg_sensor_n:.asciz "S4 sensor samples="
msg_sample:  .asciz "S4 sensor="
msg_cmd:     .asciz " cmd="
msg_clamp:   .asciz "S4 safety clamp="
msg_queue:   .asciz "S4 queue sensor="
msg_act:     .asciz " act="
msg_miss:    .asciz " deadline_miss="
msg_s4_done: .asciz "S4 done\n"

.section .bss
.align 3
sensor_head: .skip 8
sensor_tail: .skip 8
sensor_count:.skip 8
sensor_val: .skip 32
sensor_ts:  .skip 64
act_head:   .skip 8
act_tail:   .skip 8
act_count:  .skip 8
act_val:    .skip 32
act_deadline: .skip 64
.global act_clamped
act_clamped: .skip 8
s4_tick:    .skip 8
