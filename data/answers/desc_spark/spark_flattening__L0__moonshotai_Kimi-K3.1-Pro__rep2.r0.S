/* spark_flattening.S */

/*
 * Compute one flattening factor for cell ii, whose cell base is in %r8.
 * The result is returned in the low double of %xmm3.
 * %xmm1-%xmm5 are used as temporaries; all other XMM registers are preserved.
 */
    .macro COMPUTE_FACTOR
    movsd   88(%r8), %xmm1          /* Q(ii + 1, PRES) */
    subsd   -24(%r8), %xmm1         /* dp */
    movsd   144(%r8), %xmm2         /* Q(ii + 2, PRES) */
    subsd   -80(%r8), %xmm2         /* dp2 */

    andpd   %xmm7, %xmm1            /* ad  = fabs(dp) */
    andpd   %xmm7, %xmm2            /* ad2 = fabs(dp2) */
    maxsd   %xmm8, %xmm2            /* max(ad2, 1e-99), with C NaN order */

    movsd   %xmm1, %xmm5
    divsd   %xmm2, %xmm5            /* beta */

    movsd   %xmm9, %xmm3            /* 0.85 */
    subsd   %xmm5, %xmm3
    divsd   %xmm10, %xmm3           /* (0.85 - beta) / (0.85 - 0.75) */
    minsd   %xmm11, %xmm3           /* f = min(f, 1.0) */
    maxsd   %xmm12, %xmm3           /* f = max(f, 0.0) */

    movsd   64(%r8), %xmm2          /* Q(ii + 1, VELX), right */
    movsd   -48(%r8), %xmm5         /* Q(ii - 1, VELX), left */
    ucomisd %xmm2, %xmm5
    ja      1f                      /* ordered left > right: compression */

    movsd   %xmm11, %xmm3           /* f = 1.0 */
    jmp     2f

1:
    movsd   40(%r8), %xmm4          /* Q(ii, GAMC) */
    mulsd   32(%r8), %xmm4          /* gamma * pressure */
    movsd   %xmm1, %xmm5
    divsd   %xmm4, %xmm5            /* z = ad / (gamma * pressure) */

    movsd   .L_c075(%rip), %xmm4
    subsd   %xmm5, %xmm4
    divsd   .L_c05(%rip), %xmm4     /* fz = (0.75 - z) / 0.5 */
    minsd   %xmm11, %xmm4           /* fz = min(fz, 1.0) */
    maxsd   %xmm4, %xmm3            /* f = f > fz ? f : fz */
2:
    .endm

    .text
    .globl spark_flattening
    .type spark_flattening, @function
    .p2align 4
spark_flattening:
    /*
     * A factor for cell ii is used by outputs ii-1, ii, and ii+1.
     * Compute each factor once and retain the previous two:
     *   xmm13 = f(ii-2), xmm14 = f(ii-1), xmm3 = f(ii).
     */
    movq    .L_abs_mask(%rip), %xmm7
    movsd   .L_tiny(%rip), %xmm8
    movsd   .L_c085(%rip), %xmm9
    movsd   .L_denom(%rip), %xmm10
    movsd   .L_one(%rip), %xmm11
    pxor    %xmm12, %xmm12          /* 0.0 */

    leaq    112(%rsi), %r8          /* base of cell ii = -1 */
    movsd   %xmm11, %xmm14          /* harmless prime-loop initializer */

    /* Prime the pipeline with f(-1) and f(0). */
    movl    $2, %ecx
.Lprime_loop:
    COMPUTE_FACTOR
    movsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14
    addq    $56, %r8
    decl    %ecx
    jne     .Lprime_loop

    /*
     * On entry %r8 addresses cell ii = i+1.  Together with the two saved
     * factors, this supplies f(i-1), f(i), and f(i+1) for flat[i].
     */
    .p2align 4
.Loutput_loop:
    COMPUTE_FACTOR

    movsd   %xmm11, %xmm0           /* m = 1.0 */
    minsd   %xmm13, %xmm0           /* m = min(m, f(i-1)) */
    minsd   %xmm14, %xmm0           /* m = min(m, f(i))   */
    minsd   %xmm3,  %xmm0           /* m = min(m, f(i+1)) */
    movsd   %xmm0, (%rdx)

    movsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14

    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jne     .Loutput_loop

    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 3
.L_abs_mask:
    .quad   0x7fffffffffffffff
.L_tiny:
    .double 1.0e-99
.L_c085:
    .double 0.85
.L_denom:
    /* Correctly rounded double result of (0.85 - 0.75). */
    .quad   0x3fb9999999999998
.L_one:
    .double 1.0
.L_c075:
    .double 0.75
.L_c05:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
