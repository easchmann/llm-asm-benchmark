    .file   "spark_shockdetect.S"
    .globl  spark_shockdetect
    .text

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
.Lneg_tenth:
    .double -0.1
.Lsign_mask:
    .quad   0x7FFFFFFFFFFFFFFF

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

    sub     rsp, 128

    mov     r12, rdi            # r12 = n
    mov     r13, rsi            # r13 = q
    movsd   xmm15, QWORD PTR [rcx] # xmm15 = tiny
    mov     r14, rdx            # r14 = shock
    mov     r15, 0              # r15 = i = 0

.loop_start:
    cmp     r15, r12
    jge     .loop_done

    # r15 = i
    # Cell i-1: q[7*(i-1+1)+v] = q[7*i+v], base = r13 + r15*56
    # Cell i:   q[7*(i+1)+v],   base = r13 + r15*56 + 56
    # Cell i+1: q[7*(i+2)+v],   base = r13 + r15*56 + 112

    lea     r8, [r13 + r15*56]          # base for cell i-1
    lea     r9, [r8 + 56]               # base for cell i
    lea     r10, [r8 + 112]             # base for cell i+1

    # Load and compute c for cell i-1
    movsd   xmm0, QWORD PTR [r8]              # rho_{i-1}
    movsd   xmm1, QWORD PTR [r8+8]            # u_{i-1}
    movsd   xmm2, QWORD PTR [r8+32]           # p_{i-1}
    movsd   xmm3, QWORD PTR [r8+40]           # gamma_{i-1}

    # Store u_{i-1} and p_{i-1} for later use
    movsd   [rbp-16], xmm1
    movsd   [rbp-24], xmm2

    # c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    maxsd   xmm0, xmm15
    mulsd   xmm3, xmm2
    divsd   xmm3, xmm0
    sqrtsd  xmm3, xmm3
    movsd   [rbp-32], xmm3

    # Load and compute c for cell i
    movsd   xmm0, QWORD PTR [r9]              # rho_i
    movsd   xmm1, QWORD PTR [r9+32]           # p_i
    movsd   xmm2, QWORD PTR [r9+40]           # gamma_i

    movsd   [rbp-40], xmm1

    maxsd   xmm0, xmm15
    mulsd   xmm2, xmm1
    divsd   xmm2, xmm0
    sqrtsd  xmm2, xmm2
    movsd   [rbp-48], xmm2

    # Load and compute c for cell i+1
    movsd   xmm0, QWORD PTR [r10]             # rho_{i+1}
    movsd   xmm1, QWORD PTR [r10+8]           # u_{i+1}
    movsd   xmm2, QWORD PTR [r10+32]          # p_{i+1}
    movsd   xmm3, QWORD PTR [r10+40]          # gamma_{i+1}

    movsd   [rbp-56], xmm1
    movsd   [rbp-64], xmm2

    maxsd   xmm0, xmm15
    mulsd   xmm3, xmm2
    divsd   xmm3, xmm0
    sqrtsd  xmm3, xmm3
    movsd   [rbp-72], xmm3

    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd   xmm0, [rbp-24]
    movsd   xmm1, [rbp-40]
    minsd   xmm0, xmm1
    movsd   xmm2, [rbp-64]
    minsd   xmm0, xmm2

    # c_min = min(c_{i-1}, c_i, c_{i+1})
    movsd   xmm1, [rbp-32]
    movsd   xmm2, [rbp-48]
    minsd   xmm1, xmm2
    movsd   xmm3, [rbp-72]
    minsd   xmm1, xmm3

    # D_i = 0.5 * (u_{i+1} - u_{i-1})
    movsd   xmm2, [rbp-56]
    movsd   xmm3, [rbp-16]
    subsd   xmm2, xmm3
    movsd   xmm4, .Lhalf(%rip)
    mulsd   xmm2, xmm4
    movsd   [rbp-80], xmm2

    # G_i = |0.5 * (p_{i+1} - p_{i-1})|
    movsd   xmm3, [rbp-64]
    movsd   xmm4, [rbp-24]
    subsd   xmm3, xmm4
    movsd   xmm5, .Lhalf(%rip)
    mulsd   xmm3, xmm5
    movq    xmm5, .Lsign_mask(%rip)
    andpd   xmm3, xmm5
    movsd   [rbp-88], xmm3

    # threshold1 = 0.5 * p_min
    movsd   xmm5, .Lhalf(%rip)
    mulsd   xmm0, xmm5
    movsd   [rbp-96], xmm0

    # threshold2 = -0.1 * c_min
    movsd   xmm5, .Lneg_tenth(%rip)
    mulsd   xmm1, xmm5
    movsd   [rbp-104], xmm1

    # Check: G_i >= 0.5 * p_min ?
    movsd   xmm0, [rbp-88]
    movsd   xmm1, [rbp-96]
    ucomisd xmm0, xmm1
    jb      .no_shock

    # Check: D_i <= -0.1 * c_min ?
    movsd   xmm0, [rbp-80]
    movsd   xmm1, [rbp-104]
    ucomisd xmm0, xmm1
    ja      .no_shock

    # Both conditions met
    mov     QWORD PTR [r14 + r15*8], 1
    jmp     .next_iter

.no_shock:
    mov     QWORD PTR [r14 + r15*8], 0

.next_iter:
    inc     r15
    jmp     .loop_start

.loop_done:
    add     rsp, 128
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
