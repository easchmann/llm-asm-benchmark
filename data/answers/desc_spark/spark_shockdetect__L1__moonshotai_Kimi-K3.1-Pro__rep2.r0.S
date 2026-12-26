    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    /*
     * Arguments:
     *   rdi   = n
     *   rsi   = q, initially pointing at the storage for cell -1
     *   xmm0  = tiny
     *   rdx   = shock
     *
     * Keep a rolling window of sound speeds:
     *   xmm7 = c[i-1]
     *   xmm6 = c[i]
     *   xmm3 = c[i+1]
     */

    /* c[-1], from q storage cell 0. */
    movsd   0(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   32(%rsi), %xmm2
    mulsd   40(%rsi), %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm7

    /* c[0], from q storage cell 1. */
    movsd   56(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   88(%rsi), %xmm2
    mulsd   96(%rsi), %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm6

    movq    %rdi, %rcx
    .p2align 4
.Lcell_loop:
    /* Compute c[i+1], at q offset 112 for the current iteration. */
    movsd   112(%rsi), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   144(%rsi), %xmm2
    mulsd   152(%rsi), %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm3

    /* xmm1 = 0.5 * min(p[i-1], p[i], p[i+1]). */
    movsd   32(%rsi), %xmm1
    minsd   88(%rsi), %xmm1
    minsd   144(%rsi), %xmm1
    mulsd   .Lhalf(%rip), %xmm1

    /* xmm4 = -(0.1 * min(c[i-1], c[i], c[i+1])). */
    movsd   %xmm7, %xmm4
    minsd   %xmm6, %xmm4
    minsd   %xmm3, %xmm4
    mulsd   .Lneg_tenth(%rip), %xmm4

    /* xmm2 = abs(0.5 * (p[i+1] - p[i-1])). */
    movsd   144(%rsi), %xmm2
    subsd   32(%rsi), %xmm2
    mulsd   .Lhalf(%rip), %xmm2
    andpd   .Labs_mask(%rip), %xmm2

    /* xmm5 = 0.5 * (u[i+1] - u[i-1]). */
    movsd   120(%rsi), %xmm5
    subsd   8(%rsi), %xmm5
    mulsd   .Lhalf(%rip), %xmm5

    /* An unordered comparison also takes the non-shock path. */
    ucomisd %xmm1, %xmm2
    jb      .Lno_shock
    ucomisd %xmm5, %xmm4
    jb      .Lno_shock

    movq    $1, (%rdx)
    jmp     .Ladvance

.Lno_shock:
    movq    $0, (%rdx)

.Ladvance:
    /* Slide the sound-speed window and all memory pointers. */
    movsd   %xmm6, %xmm7
    movsd   %xmm3, %xmm6
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lcell_loop

    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0
.Lhalf:
    .quad   0x3fe0000000000000
.Lneg_tenth:
    .quad   0xbfb999999999999a

    .section .note.GNU-stack,"",@progbits
