    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff, 0
    .p2align 3
.LC_one:
    .double 1.0
.LC_tiny:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_beta_width:
    .double 0.1
.LC_half:
    .double 0.5

    .text
    .p2align 4
    .globl spark_flattening
    .type  spark_flattening, @function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Lsf_done

    movapd  .LC_abs_mask(%rip), %xmm6
    xorpd   %xmm5, %xmm5              /* 0.0 */
    movsd   .LC_one(%rip), %xmm7      /* 1.0 */

    /*
     * Cell size is 56 bytes.  %r8 points to cell j for the first
     * inner iteration, initially j = -1, hence q + 56 * (-1 + 3).
     */
    leaq    112(%rsi), %r8

.Lsf_outer:
    movapd  %xmm7, %xmm0              /* m = 1.0 */
    movq    %r8, %r10                 /* base of cell j */
    movl    $3, %ecx                  /* j = i-1, i, i+1 */

.Lsf_inner:
    /* d1 = |p[j+1] - p[j-1]| */
    movsd   88(%r10), %xmm1
    subsd   -24(%r10), %xmm1
    andpd   %xmm6, %xmm1

    /* denominator for beta = max(|p[j+2] - p[j-2]|, 1e-99) */
    movsd   144(%r10), %xmm2
    subsd   -80(%r10), %xmm2
    andpd   %xmm6, %xmm2
    maxsd   .LC_tiny(%rip), %xmm2

    movapd  %xmm1, %xmm3              /* preserve d1 for z */
    divsd   %xmm2, %xmm1              /* beta */

    /* f = max(0, min(1, (0.85-beta)/(0.85-0.75))) */
    movsd   .LC_085(%rip), %xmm2
    subsd   %xmm1, %xmm2
    divsd   .LC_beta_width(%rip), %xmm2
    minsd   %xmm7, %xmm2
    maxsd   %xmm5, %xmm2

    /* z = d1 / (gamma[j] * p[j]) */
    movsd   32(%r10), %xmm4
    mulsd   40(%r10), %xmm4
    divsd   %xmm4, %xmm3

    /* Compare u[j+1] with u[j-1]. */
    movsd   64(%r10), %xmm4
    ucomisd -48(%r10), %xmm4
    jb      .Lsf_shock

    movapd  %xmm7, %xmm2              /* non-shock case: f = 1 */
    jmp     .Lsf_merge

.Lsf_shock:
    /* f = max(f, min(1, (0.75-z)/(0.75-0.25))) */
    movsd   .LC_075(%rip), %xmm4
    subsd   %xmm3, %xmm4
    divsd   .LC_half(%rip), %xmm4
    minsd   %xmm7, %xmm4
    maxsd   %xmm4, %xmm2

.Lsf_merge:
    minsd   %xmm2, %xmm0              /* m = min(m, f) */

    addq    $56, %r10
    decl    %ecx
    jne     .Lsf_inner

    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8
    decq    %rdi
    jne     .Lsf_outer

.Lsf_done:
    ret
    .size spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
