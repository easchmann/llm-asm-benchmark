    .file   "spark_shockdetect.S"
    .globl  spark_shockdetect
    .text

    .section .rodata
    .align 8
.Lhalf:
    .quad   0x3FE0000000000000    # 0.5
.Lneg_tenth:
    .quad   0xC020000000000000    # -0.1
.Lsign_mask:
    .quad   0x7FFFFFFFFFFFFFFF    # mask to clear sign bit

    .text

spark_shockdetect:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r8
    push    r9
    push    r10
    push    r11

    sub     rsp, 112

    mov     r12, rdi
    mov     r13, rsi
    mov     r14, rcx
    movsd   [rbp-8], xmm0

    xor     r15, r15

.loop_start:
    cmp     r15, r12
    jge     .loop_end

    mov     r8, r15
    imul    r8, r8, 56
    lea     r9, [r13 + r8]

    lea     r10, [r15 + 1]
    imul    r10, r10, 56
    lea     r10, [r13 + r10]

    lea     r11, [r15 + 2]
    imul    r11, r11, 56
    lea     r11, [r13 + r11]

    # Cell i-1
    movsd   xmm0, [r9]
    movsd   xmm1, [r9+8]
    movsd   xmm2, [r9+32]
    movsd   xmm3, [r9+40]
    movsd   [rbp-16], xmm1
    movsd   [rbp-24], xmm2
    movsd   xmm4, [rbp-8]
    maxsd   xmm0, xmm4
    mulsd   xmm3, xmm2
    divsd   xmm3, xmm0
    sqrtsd  xmm3, xmm3
    movsd   [rbp-32], xmm3

    # Cell i
    movsd   xmm0, [r10]
    movsd   xmm1, [r10+32]
    movsd   xmm2, [r10+40]
    movsd   [rbp-40], xmm1
    movsd   xmm4, [rbp-8]
    maxsd   xmm0, xmm4
    mulsd   xmm2, xmm1
    divsd   xmm2, xmm0
    sqrtsd  xmm2, xmm2
    movsd   [rbp-48], xmm2

    # Cell i+1
    movsd   xmm0, [r11]
    movsd   xmm1, [r11+8]
    movsd   xmm2, [r11+32]
    movsd   xmm3, [r11+40]
    movsd   [rbp-56], xmm1
    movsd   [rbp-64], xmm2
    movsd   xmm4, [rbp-8]
    maxsd   xmm0, xmm4
    mulsd   xmm3, xmm2
    divsd   xmm3, xmm0
    sqrtsd  xmm3, xmm3
    movsd   [rbp-72], xmm3

    # p_min
    movsd   xmm0, [rbp-24]
    movsd   xmm1, [rbp-40]
    minsd   xmm0, xmm1
    movsd   xmm2, [rbp-64]
    minsd   xmm0, xmm2

    # c_min
    movsd   xmm1, [rbp-32]
    movsd   xmm2, [rbp-48]
    minsd   xmm1, xmm2
    movsd   xmm3, [rbp-72]
    minsd   xmm1, xmm3

    # D_i = 0.5 * (u_ip1 - u_im1)
    movsd   xmm2, [rbp-56]
    movsd   xmm3, [rbp-16]
    subsd   xmm2, xmm3
    movsd   xmm4, .Lhalf(%rip)
    mulsd   xmm2, xmm4
    movsd   [rbp-80], xmm2

    # G_i = |0.5 * (p_ip1 - p_im1)|
    movsd   xmm3, [rbp-64]
    movsd   xmm4, [rbp-24]
    subsd   xmm3, xmm4
    movsd   xmm4, .Lhalf(%rip)
    mulsd   xmm3, xmm4
    movq    xmm4, qword ptr .Lsign_mask(%rip)
    andpd   xmm3, xmm4
    movsd   [rbp-88], xmm3

    # 0.5 * p_min
    movsd   xmm4, .Lhalf(%rip)
    mulsd   xmm0, xmm4
    movsd   [rbp-96], xmm0

    # -0.1 * c_min
    movsd   xmm4, .Lneg_tenth(%rip)
    mulsd   xmm1, xmm4
    movsd   [rbp-104], xmm1

    # Check conditions
    movsd   xmm0, [rbp-88]
    movsd   xmm1, [rbp-96]
    ucomisd xmm0, xmm1
    jb      .no_shock

    movsd   xmm0, [rbp-80]
    movsd   xmm1, [rbp-104]
    ucomisd xmm0, xmm1
    ja      .no_shock

.has_shock:
    movq    [r14 + r15*8], 1
    jmp     .next_iter

.no_shock:
    movq    [r14 + r15*8], 0

.next_iter:
    inc     r15
    jmp     .loop_start

.loop_end:
    add     rsp, 112
    pop     r11
    pop     r10
    pop     r9
    pop     r8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
