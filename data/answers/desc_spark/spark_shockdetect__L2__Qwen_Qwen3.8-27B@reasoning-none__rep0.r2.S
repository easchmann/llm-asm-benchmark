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

    mov     r12, rdi        # n
    mov     r13, rsi        # q pointer
    mov     r14, rcx        # tiny
    mov     r15, rdx        # shock pointer

    mov     r11, r12        # loop counter (i)

.loop_start:
    test    r11, r11
    jge     .loop_done

    # r11 = i
    # Cell i-1: offset = 56*i
    # Cell i: offset = 56*(i+1)
    # Cell i+1: offset = 56*(i+2)

    lea     r8, [r13 + r11*56]          # pointer to cell i-1
    lea     r9, [r13 + r11*56 + 56]     # pointer to cell i
    lea     r10, [r13 + r11*56 + 112]   # pointer to cell i+1

    # Cell i-1:
    movsd   xmm0, [r8]          # density
    movsd   xmm1, [r8+8]        # x-velocity
    movsd   xmm2, [r8+32]       # pressure
    movsd   xmm3, [r8+40]       # gamma
    movsd   [rbp-16], xmm1      # u_{i-1}
    movsd   [rbp-24], xmm2      # p_{i-1}
    movsd   xmm4, [rsp+48]      # tiny (stored below rbp frame? let's use a proper location)
    maxsd   xmm0, xmm4
    mulsd   xmm3, xmm2
    divsd   xmm3, xmm0
    sqrtsd  xmm3, xmm3
    movsd   [rbp-32], xmm3      # c_{i-1}

    # Cell i:
    movsd   xmm0, [r9]          # density
    movsd   xmm1, [r9+32]       # pressure
    movsd   xmm2, [r9+40]       # gamma
    movsd   [rbp-40], xmm1      # p_i
    movsd   xmm4, [rsp+48]      # tiny
    maxsd   xmm0, xmm4
    mulsd   xmm2, xmm1
    divsd   xmm2, xmm0
    sqrtsd  xmm2, xmm2
    movsd   [rbp-48], xmm2      # c_i

    # Cell i+1:
    movsd   xmm0, [r10]         # density
    movsd   xmm1, [r10+8]       # x-velocity
    movsd   xmm2, [r10+32]      # pressure
    movsd   xmm3, [r10+40]      # gamma
    movsd   [rbp-56], xmm1      # u_{i+1}
    movsd   [rbp-64], xmm2      # p_{i+1}
    movsd   xmm4, [rsp+48]      # tiny
    maxsd   xmm0, xmm4
    mulsd   xmm3, xmm2
    divsd   xmm3, xmm0
    sqrtsd  xmm3, xmm3
    movsd   [rbp-72], xmm3      # c_{i+1}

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
    movsd   xmm4, .Lhalf(%rip)
    mulsd   xmm3, xmm4
    movq    xmm4, .Lsign_mask(%rip)
    andpd   xmm3, xmm4
    movsd   [rbp-88], xmm3

    # threshold1 = 0.5 * p_min
    movsd   xmm4, .Lhalf(%rip)
    mulsd   xmm0, xmm4
    movsd   [rbp-96], xmm0

    # threshold2 = -0.1 * c_min
    movsd   xmm4, .Lneg_tenth(%rip)
    mulsd   xmm1, xmm4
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
    movq    [r15 + r11*8], 1
    jmp     .next_iter

.no_shock:
    movq    [r15 + r11*8], 0

.next_iter:
    inc     r11
    jmp     .loop_start

.loop_done:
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
