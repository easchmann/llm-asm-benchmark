    .text
    .globl ni_flattening
    .type ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell i occupies q[7*(i+2) .. 7*(i+2)+6], i.e. byte offset 56*(i+2).
 * Within a cell: 0 rho, 8 u, 16 v, 24 w, 32 p, 40 gamma, 48 e.
 */
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lone(%rip),  %xmm8       /* 1.0    */
    movsd   .Ltiny(%rip), %xmm9       /* 1e-99  */
    movsd   .Lc85(%rip),  %xmm10      /* 0.85   */
    movsd   .Ld10(%rip),  %xmm11      /* 0.10   */
    movsd   .Lc75(%rip),  %xmm12      /* 0.75   */
    movsd   .Ld50(%rip),  %xmm13      /* 0.50   */
    movapd  .Labs(%rip),  %xmm14      /* |x| mask */
    xorpd   %xmm15, %xmm15            /* 0.0    */

    leaq    112(%rsi), %rcx           /* &cell 0 */
    xorl    %eax, %eax                /* i = 0  */

.Lloop:
    /* d1 = |p[i+1] - p[i-1]| */
    movsd   88(%rcx), %xmm0
    subsd   -24(%rcx), %xmm0
    andpd   %xmm14, %xmm0

    /* d2 = |p[i+2] - p[i-2]| */
    movsd   144(%rcx), %xmm1
    subsd   -80(%rcx), %xmm1
    andpd   %xmm14, %xmm1

    /* b = d1 / max(d2, 1e-99) */
    maxsd   %xmm9, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* z = d1 / (gamma[i] * p[i]) */
    movsd   40(%rcx), %xmm3
    mulsd   32(%rcx), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    movapd  %xmm10, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm11, %xmm5
    minsd   %xmm8, %xmm5
    maxsd   %xmm15, %xmm5

    /* f = 1 */
    movapd  %xmm8, %xmm6

    /* if (u[i+1] < u[i]) */
    movsd   64(%rcx), %xmm7
    ucomisd 8(%rcx), %xmm7
    jae     .Lstore

    /* f = max(a, min(1, (0.75 - z)/0.50)) */
    movapd  %xmm12, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm13, %xmm6
    minsd   %xmm8, %xmm6
    maxsd   %xmm5, %xmm6

.Lstore:
    minsd   %xmm8, %xmm6              /* min(1, f) */
    movsd   %xmm6, (%rdx,%rax,8)

    addq    $56, %rcx
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labs:  .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
.Lone:  .double 1.0
.Ltiny: .double 1e-99
.Lc85:  .double 0.85
.Ld10:  .double 0.10
.Lc75:  .double 0.75
.Ld50:  .double 0.50

    .section .note.GNU-stack,"",@progbits
