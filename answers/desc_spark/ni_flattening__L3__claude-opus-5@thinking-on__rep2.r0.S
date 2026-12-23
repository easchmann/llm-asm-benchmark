/* ni_flattening: PPM-style flattening coefficients
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -2 .. n+1.
 *   value v of cell j  ->  q[7*(j+2)+v]
 *   v: 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 eint
 */

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    /* rax = address of cell i (i = 0): q + 56*(0+2) = q + 112 */
    leaq    112(%rsi), %rax
    xorl    %ecx, %ecx

    movapd  .Labsmask(%rip), %xmm10      /* |x| mask            */
    movapd  .Lone(%rip),     %xmm11      /* 1.0                 */
    movsd   .Lp85(%rip),     %xmm12      /* 0.85                */
    movsd   .Lp10(%rip),     %xmm13      /* 0.10                */
    movsd   .Lp75(%rip),     %xmm14      /* 0.75                */
    movsd   .Lp50(%rip),     %xmm15      /* 0.50                */
    xorpd   %xmm5,  %xmm5                /* 0.0                 */

    .p2align 4
.Lloop:
    /* d = |p(i+1) - p(i-1)| */
    movsd   88(%rax),  %xmm0             /* p(i+1)              */
    subsd   -24(%rax), %xmm0             /* - p(i-1)            */
    andpd   %xmm10, %xmm0                /* d                   */

    /* den = max(|p(i+2) - p(i-2)|, 1e-99) */
    movsd   144(%rax), %xmm1             /* p(i+2)              */
    subsd   -80(%rax), %xmm1             /* - p(i-2)            */
    andpd   %xmm10, %xmm1
    maxsd   .Ltiny(%rip), %xmm1

    /* b = d / den */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                 /* b                   */

    /* z = d / (gamma(i) * p(i)) */
    movsd   40(%rax), %xmm3              /* gamma(i)            */
    mulsd   32(%rax), %xmm3              /* * p(i)              */
    divsd   %xmm3, %xmm0                 /* z                   */

    /* t1 = clamp((0.85 - b)/0.10, 0, 1) */
    movapd  %xmm12, %xmm4
    subsd   %xmm2,  %xmm4
    divsd   %xmm13, %xmm4
    maxsd   %xmm5,  %xmm4
    minsd   %xmm11, %xmm4

    /* t2 = min((0.75 - z)/0.50, 1) */
    movapd  %xmm14, %xmm6
    subsd   %xmm0,  %xmm6
    divsd   %xmm15, %xmm6
    minsd   %xmm11, %xmm6

    /* t = min(max(t1, t2), 1) */
    maxsd   %xmm6,  %xmm4
    minsd   %xmm11, %xmm4

    /* flat[i] = (u(i+1) < u(i)) ? t : 1.0 */
    movsd   64(%rax), %xmm7              /* u(i+1)              */
    cmpltsd 8(%rax),  %xmm7              /* mask                */
    movapd  %xmm7, %xmm8
    andpd   %xmm4, %xmm8                 /* mask & t            */
    andnpd  %xmm11, %xmm7                /* ~mask & 1.0         */
    orpd    %xmm7, %xmm8
    movsd   %xmm8, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Lret:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lone:
    .double 1.0
    .double 1.0
.Lp85:
    .double 0.85
.Lp10:
    .double 0.10
.Lp75:
    .double 0.75
.Lp50:
    .double 0.50
.Ltiny:
    .double 1e-99

    .section .note.GNU-stack,"",@progbits
