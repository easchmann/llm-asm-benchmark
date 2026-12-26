/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * Arguments (System V):
 *   rdi = n
 *   rsi = q        (7 doubles per cell, cells -1 .. n)
 *   xmm0 = tiny    (tau)
 *   rdx = shock    (n longs, output only)
 *
 * Cell k (physical index k+1) fields, 56 bytes per cell:
 *   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e
 */
    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    movsd   %xmm0, %xmm14                /* xmm14 = tau */
    movsd   .LC_half(%rip), %xmm13       /* xmm13 = 0.5 */
    movsd   .LC_tenth(%rip), %xmm12      /* xmm12 = -0.1 */
    movq    .LC_abs(%rip), %xmm11        /* xmm11 = abs mask */

    testq   %rdi, %rdi
    jle     .Lret

    /* c_{-1}: sound speed of physical cell 0 -> xmm2
       c = sqrt(gamma*p / max(rho, tau)) */
    movsd   0(%rsi), %xmm1               /* rho_{-1} */
    maxsd   %xmm14, %xmm1                /* max(rho_{-1}, tau) */
    movsd   40(%rsi), %xmm2              /* gamma_{-1} */
    mulsd   32(%rsi), %xmm2              /* gamma_{-1} * p_{-1} */
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2                 /* c_{-1} */

    /* c_0: sound speed of physical cell 1 -> xmm3 */
    movsd   56(%rsi), %xmm1              /* rho_0 */
    maxsd   %xmm14, %xmm1                /* max(rho_0, tau) */
    movsd   96(%rsi), %xmm3              /* gamma_0 */
    mulsd   88(%rsi), %xmm3              /* gamma_0 * p_0 */
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3                 /* c_0 */

    xorl    %ecx, %ecx                   /* i = 0 */
    movq    %rsi, %r8                    /* r8 -> q[7*i] = cell i-1 */

.Lloop:
    /* c_{i+1} -> xmm4 (physical cell i+2 at offset 112) */
    movsd   112(%r8), %xmm1              /* rho_{i+1} */
    maxsd   %xmm14, %xmm1                /* max(rho_{i+1}, tau) */
    movsd   152(%r8), %xmm4              /* gamma_{i+1} */
    mulsd   144(%r8), %xmm4              /* gamma_{i+1} * p_{i+1} */
    divsd   %xmm1, %xmm4
    sqrtsd  %xmm4, %xmm4                 /* c_{i+1} */

    /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
    movapd  %xmm2, %xmm7
    minsd   %xmm3, %xmm7
    minsd   %xmm4, %xmm7                 /* xmm7 = c_min */

    /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movsd   32(%r8), %xmm8               /* p_{i-1} */
    minsd   88(%r8), %xmm8               /* p_i */
    minsd   144(%r8), %xmm8              /* p_{i+1} */
                                         /* xmm8 = p_min */

    /* G = |0.5*(p_{i+1} - p_{i-1})| */
    movsd   144(%r8), %xmm10
    subsd   32(%r8), %xmm10
    mulsd   %xmm13, %xmm10
    andpd   %xmm11, %xmm10               /* xmm10 = G */

    /* D = 0.5*(u_{i+1} - u_{i-1}) */
    movsd   120(%r8), %xmm9
    subsd   8(%r8), %xmm9
    mulsd   %xmm13, %xmm9                /* xmm9 = D */

    /* condition A: G >= 0.5*p_min  <=>  0.5*p_min <= G */
    mulsd   %xmm13, %xmm8                /* 0.5*p_min */
    cmplesd %xmm10, %xmm8                /* xmm8 = mask(0.5*p_min <= G) */

    /* condition B: D <= -0.1*c_min */
    mulsd   %xmm12, %xmm7                /* -0.1*c_min */
    cmplesd %xmm7, %xmm9                 /* xmm9 = mask(D <= -0.1*c_min) */

    andpd   %xmm9, %xmm8                 /* A && B: 0 or all-ones */
    movq    %xmm8, %rax
    andq    $1, %rax                     /* -> 0 or 1 */
    movq    %rax, (%rdx,%rcx,8)          /* shock[i] */

    /* rotate: c_{i-1} <- c_i, c_i <- c_{i+1} */
    movapd  %xmm3, %xmm2
    movapd  %xmm4, %xmm3

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Lret:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.LC_half:
    .double 0.5
.LC_tenth:
    .double -0.1
.LC_abs:
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
