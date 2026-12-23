    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC_eta:
    .double 1.0e-99
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_025:
    .double 0.25
.LC_one:
    .double 1.0

    /*
     * Compute f_j for the cell whose density is addressed by r8.
     * The result is returned in xmm0.  xmm0-xmm3 are clobbered;
     * xmm14 and xmm15 hold the two constant denominators.
     *
     * Relative to r8:
     *   p[j-2]  = -80, p[j-1] = -24, p[j] = 32
     *   p[j+1]  =  88, p[j+2] = 144
     *   u[j-1]  = -48, u[j+1] = 64
     *   gamma[j] = 40
     */
    .macro COMPUTE_F
    movsd   64(%r8), %xmm0
    ucomisd -48(%r8), %xmm0       /* u[j+1] compared with u[j-1] */
    jp      1f                    /* Unordered: the < condition is false. */
    jae     1f                    /* Not a compression: f_j = 1. */

    /* Delta p_j = abs(p[j+1] - p[j-1]). */
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   .LC_abs_mask(%rip), %xmm0

    /* Denominator of b_j: max(eta, abs(p[j+2] - p[j-2])). */
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   .LC_abs_mask(%rip), %xmm1
    movsd   .LC_eta(%rip), %xmm2
    maxsd   %xmm1, %xmm2

    /* b_j, followed by a_j = max(0, min(1, (0.85-b_j)/0.10)). */
    movapd  %xmm0, %xmm1
    divsd   %xmm2, %xmm1
    movsd   .LC_085(%rip), %xmm2
    subsd   %xmm1, %xmm2
    divsd   %xmm15, %xmm2
    minsd   .LC_one(%rip), %xmm2
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2          /* xmm2 = a_j */

    /* Z_j = Delta p_j / (gamma_j * p_j). */
    movsd   32(%r8), %xmm3
    mulsd   40(%r8), %xmm3
    movapd  %xmm0, %xmm1
    divsd   %xmm3, %xmm1

    /* min(1, (0.75-Z_j)/0.50), then max with a_j. */
    movsd   .LC_075(%rip), %xmm3
    subsd   %xmm1, %xmm3
    divsd   %xmm14, %xmm3
    minsd   .LC_one(%rip), %xmm3
    maxsd   %xmm3, %xmm2
    movapd  %xmm2, %xmm0
    jmp     2f

1:
    movsd   .LC_one(%rip), %xmm0
2:
    .endm

    .text
    .p2align 4
    .globl spark_flattening
    .type  spark_flattening, @function
spark_flattening:
    /* Form the denominators exactly as double-precision subtractions. */
    movsd   .LC_085(%rip), %xmm15
    subsd   .LC_075(%rip), %xmm15   /* 0.85 - 0.75 */
    movsd   .LC_075(%rip), %xmm14
    subsd   .LC_025(%rip), %xmm14   /* 0.75 - 0.25 */

    /* r8 addresses cell j, initially j = -1. */
    leaq    112(%rsi), %r8

    /* Prime the three-cell window with f[-1] and f[0]. */
    COMPUTE_F
    movapd  %xmm0, %xmm12           /* f[i-1], initially f[-1] */

    addq    $56, %r8
    COMPUTE_F
    movapd  %xmm0, %xmm13           /* f[i], initially f[0] */

    addq    $56, %r8                /* Address cell i+1, initially cell 1. */

.Loutput_loop:
    COMPUTE_F                       /* xmm0 = f[i+1] */

    movapd  %xmm12, %xmm1
    minsd   %xmm13, %xmm1
    minsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)           /* flat[i] = min of the window */

    movapd  %xmm13, %xmm12
    movapd  %xmm0, %xmm13

    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jne     .Loutput_loop

    ret
    .size spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
