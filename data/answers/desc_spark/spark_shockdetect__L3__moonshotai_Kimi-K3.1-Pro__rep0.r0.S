    .section .rodata
    .p2align 4
.L_abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.L_half:
    .quad 0x3fe0000000000000       /* 0.5 */
.L_minus_tenth:
    .quad 0xbfb999999999999a       /* -0.1 */

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    /*
     * rdi = n, rsi = q, xmm0 = tiny, rdx = shock.
     * At each iteration, rsi points to cell i-1.  Cells i and i+1
     * are therefore 56 and 112 bytes farther along, respectively.
     */
    testq   %rdi, %rdi
    jle     .L_done

.L_loop:
    movq    $0, (%rdx)

    /* Minimum of the three pressures. */
    movsd   32(%rsi), %xmm1          /* pressure of cell i-1 */
    movsd   88(%rsi), %xmm2          /* pressure of cell i */
    minsd   %xmm2, %xmm1
    movsd   144(%rsi), %xmm2         /* pressure of cell i+1 */
    minsd   %xmm2, %xmm1

    /* 0.5 * abs(p(i+1) - p(i-1)) >= 0.5 * minimum pressure. */
    movsd   32(%rsi), %xmm3
    subsd   %xmm3, %xmm2
    andpd   .L_abs_mask(%rip), %xmm2
    mulsd   .L_half(%rip), %xmm2
    mulsd   .L_half(%rip), %xmm1
    ucomisd %xmm1, %xmm2
    jb      .L_next                  /* Also rejects an unordered result. */

    /* 0.5 * (u(i+1) - u(i-1)), retained in xmm2. */
    movsd   120(%rsi), %xmm2
    subsd   8(%rsi), %xmm2
    mulsd   .L_half(%rip), %xmm2

    /* Sound speed of cell i-1: sqrt(gamma*p/max(rho,tiny)). */
    movsd   0(%rsi), %xmm3
    maxsd   %xmm0, %xmm3
    movsd   40(%rsi), %xmm4
    mulsd   32(%rsi), %xmm4
    divsd   %xmm3, %xmm4
    sqrtsd  %xmm4, %xmm1

    /* Sound speed of cell i, and update the minimum. */
    movsd   56(%rsi), %xmm3
    maxsd   %xmm0, %xmm3
    movsd   96(%rsi), %xmm4
    mulsd   88(%rsi), %xmm4
    divsd   %xmm3, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   %xmm4, %xmm1

    /* Sound speed of cell i+1, and update the minimum. */
    movsd   112(%rsi), %xmm3
    maxsd   %xmm0, %xmm3
    movsd   152(%rsi), %xmm4
    mulsd   144(%rsi), %xmm4
    divsd   %xmm3, %xmm4
    sqrtsd  %xmm4, %xmm4
    minsd   %xmm4, %xmm1

    /* Require velocity difference <= -0.1 * minimum sound speed. */
    mulsd   .L_minus_tenth(%rip), %xmm1
    ucomisd %xmm1, %xmm2
    jp      .L_next
    ja      .L_next

    movq    $1, (%rdx)

.L_next:
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .L_loop

.L_done:
    ret
    .size spark_shockdetect, .-spark_shockdetect
