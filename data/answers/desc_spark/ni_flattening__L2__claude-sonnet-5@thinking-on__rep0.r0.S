/* ni_flattening: computes flattening coefficients
 * void ni_flattening(long n, const double *q, double *flat)
 * SysV x86-64 ABI: rdi=n, rsi=q, rdx=flat
 */

    .section .rodata
    .align 8
abs_mask:
    .quad 0x7fffffffffffffff
    .align 8
eta_const:
    .double 1e-99
    .align 8
const_085:
    .double 0.85
    .align 8
const_010:
    .double 0.10
    .align 8
const_075:
    .double 0.75
    .align 8
const_050:
    .double 0.50
    .align 8
one_const:
    .double 1.0
    .align 8
zero_const:
    .double 0.0

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    movq    %rsi, %r9
    addq    $112, %r9        /* r9 = address of cell 0's base (q + 56*(0+2)) */
    movq    %rdx, %r10        /* r10 = flat pointer */
    xorq    %rcx, %rcx        /* i = 0 */

.Lloop:
    movsd   -80(%r9), %xmm0   /* p_{i-2} */
    movsd   -24(%r9), %xmm1   /* p_{i-1} */
    movsd    32(%r9), %xmm2   /* p_i     */
    movsd    88(%r9), %xmm3   /* p_{i+1} */
    movsd   144(%r9), %xmm4   /* p_{i+2} */
    movsd     8(%r9), %xmm5   /* u_i     */
    movsd    64(%r9), %xmm6   /* u_{i+1} */
    movsd    40(%r9), %xmm7   /* gamma_i */

    subsd   %xmm1, %xmm3           /* xmm3 = p_{i+1} - p_{i-1} */
    andpd   abs_mask(%rip), %xmm3  /* xmm3 = Delta p_i */

    subsd   %xmm0, %xmm4           /* xmm4 = p_{i+2} - p_{i-2} */
    andpd   abs_mask(%rip), %xmm4  /* xmm4 = |p_{i+2}-p_{i-2}| */

    movsd   eta_const(%rip), %xmm0
    maxsd   %xmm4, %xmm0           /* xmm0 = denom = max(eta, |...|) */

    movsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1           /* xmm1 = b_i */

    movsd   const_085(%rip), %xmm4
    subsd   %xmm1, %xmm4           /* xmm4 = 0.85 - b_i */
    divsd   const_010(%rip), %xmm4 /* xmm4 = (0.85-b_i)/0.10 */
    movsd   one_const(%rip), %xmm0
    minsd   %xmm0, %xmm4
    movsd   zero_const(%rip), %xmm0
    maxsd   %xmm0, %xmm4           /* xmm4 = a_i */

    mulsd   %xmm2, %xmm7           /* xmm7 = gamma_i * p_i */
    divsd   %xmm7, %xmm3           /* xmm3 = Z_i */

    movsd   const_075(%rip), %xmm0
    subsd   %xmm3, %xmm0           /* xmm0 = 0.75 - Z_i */
    divsd   const_050(%rip), %xmm0 /* xmm0 = (0.75-Z_i)/0.50 */
    movsd   one_const(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   zero_const(%rip), %xmm1
    maxsd   %xmm1, %xmm0           /* xmm0 = clamped candidate */
    maxsd   %xmm4, %xmm0           /* xmm0 = f_mix = max(a_i, candidate) */

    comisd  %xmm5, %xmm6           /* compare u_{i+1} to u_i */
    jb      .Lstore                /* if u_{i+1} < u_i, keep f_mix */
    movsd   one_const(%rip), %xmm0 /* otherwise f_i = 1.0 */

.Lstore:
    movsd   %xmm0, (%r10)

    addq    $56, %r9
    addq    $8, %r10
    incq    %rcx
    cmpq    %rcx, %rdi
    jg      .Lloop

.Lret:
    ret
    .size ni_flattening, .-ni_flattening
