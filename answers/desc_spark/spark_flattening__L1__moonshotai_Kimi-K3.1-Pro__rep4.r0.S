    .section .rodata
    .p2align 4
.L_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.L_one:
    .double 1.0
.L_tiny:
    .double 1.0e-99
.L_085:
    .double 0.85
.L_075:
    .double 0.75
.L_05:
    .double 0.5

    .text
    .p2align 4
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    xorpd   %xmm8, %xmm8                 /* constant 0.0 */
    movdqa  .L_abs_mask(%rip), %xmm9

    /* Form 0.85 - 0.75 with double-precision arithmetic. */
    movsd   .L_085(%rip), %xmm10
    subsd   .L_075(%rip), %xmm10

    /*
     * For outer iteration i, r10 points to cell i-3.
     * At the start of an inner iteration, r8 points to cell j-2.
     * Each cell occupies 56 bytes.
     */
    movq    %rsi, %r10

.L_outer:
    movsd   .L_one(%rip), %xmm0          /* m = 1 */
    movq    %r10, %r8
    movl    $3, %r9d

.L_inner:
    /* d1 = fabs(p[j+1] - p[j-1]) */
    movsd   200(%r8), %xmm1
    subsd   88(%r8), %xmm1
    andpd   %xmm9, %xmm1

    /* d2 = fabs(p[j+2] - p[j-2]) */
    movsd   256(%r8), %xmm2
    subsd   32(%r8), %xmm2
    andpd   %xmm9, %xmm2

    movapd  %xmm1, %xmm4                 /* preserve d1 for z */

    /* beta = d1 / max(d2, 1e-99) */
    movsd   .L_tiny(%rip), %xmm3
    maxsd   %xmm2, %xmm3
    divsd   %xmm3, %xmm1

    /* z = d1 / (gamma[j] * p[j]) */
    movsd   152(%r8), %xmm5
    mulsd   144(%r8), %xmm5
    divsd   %xmm5, %xmm4

    /* f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
    movsd   .L_085(%rip), %xmm6
    subsd   %xmm1, %xmm6
    divsd   %xmm10, %xmm6
    minsd   .L_one(%rip), %xmm6
    maxsd   %xmm8, %xmm6

    /*
     * Compare u[j-1] with u[j+1].  The ordered-greater-than case is
     * precisely u[j+1] < u[j-1].  Otherwise f becomes 1, so updating
     * m can simply be skipped.
     */
    movsd   64(%r8), %xmm7
    comisd  176(%r8), %xmm7
    jbe     .L_inner_next

    /* f = max(f, min(1, (0.75 - z) / (0.75 - 0.25))) */
    movsd   .L_075(%rip), %xmm7
    subsd   %xmm4, %xmm7
    divsd   .L_05(%rip), %xmm7
    minsd   .L_one(%rip), %xmm7
    maxsd   %xmm7, %xmm6

    /* m = min(m, f) */
    minsd   %xmm6, %xmm0

.L_inner_next:
    addq    $56, %r8
    decl    %r9d
    jne     .L_inner

    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $56, %r10
    decq    %rdi
    jne     .L_outer

    ret
    .size spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
