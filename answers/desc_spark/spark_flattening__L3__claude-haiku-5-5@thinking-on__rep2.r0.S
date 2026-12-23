/* spark_flattening(long n, const double *q, double *flat)
 * x86-64 SysV, GNU as, AT&T syntax. Scalar SSE2 only.
 *
 * Cell c (c = -3 .. n+2) starts at byte offset 56*(c+3) in q:
 *   +0 density, +8 x-velocity, +16 y-vel, +24 z-vel,
 *   +32 pressure, +40 gamma, +48 internal energy.
 */

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    /* constants */
    movsd   .Lc085(%rip), %xmm8        /* 0.85                  */
    movsd   .Lc075(%rip), %xmm9        /* 0.75                  */
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10              /* 0.85-0.75 (exact)     */
    movsd   .Lc05(%rip), %xmm11        /* 0.75-0.25 = 0.5       */
    movsd   .Lctiny(%rip), %xmm12      /* 1e-99                 */
    movsd   .Lc1(%rip), %xmm13         /* 1.0                   */
    pcmpeqd %xmm14, %xmm14
    psrlq   $1, %xmm14                 /* abs mask 0x7fff...    */

    xorl    %r8d, %r8d                 /* i = 0                 */
    leaq    168(%rsi), %r9             /* &cell(i) = q+56*(i+3) */

.Louter:
    leaq    -56(%r9), %r10             /* &cell(j), j = i-1     */
    movl    $3, %ecx                   /* three values of j     */
    movapd  %xmm13, %xmm15             /* result = 1.0          */

.Linner:
    /* d = |P(j+1) - P(j-1)| */
    movsd   88(%r10), %xmm0
    subsd   -24(%r10), %xmm0
    andpd   %xmm14, %xmm0
    /* den = max(|P(j+2) - P(j-2)|, 1e-99) */
    movsd   144(%r10), %xmm1
    subsd   -80(%r10), %xmm1
    andpd   %xmm14, %xmm1
    maxsd   %xmm12, %xmm1
    /* beta = d / den -> xmm2 */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    /* z = d / (gamma_j * P(j)) -> xmm4 */
    movsd   32(%r10), %xmm3
    mulsd   40(%r10), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    /* if !(vx(j+1) < vx(j-1)) value is 1: skip */
    movsd   64(%r10), %xmm5
    ucomisd -48(%r10), %xmm5
    jae     .Lnext

    /* t1 = clamp((0.85 - beta)/(0.85-0.75), 0, 1) -> xmm5 */
    movapd  %xmm8, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm10, %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5
    minsd   %xmm13, %xmm5

    /* t2 = min((0.75 - z)/(0.75-0.25), 1) -> xmm6 */
    movapd  %xmm9, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm11, %xmm6
    minsd   %xmm13, %xmm6

    /* v = max(t1, t2); result = min(result, v) */
    maxsd   %xmm6, %xmm5
    minsd   %xmm5, %xmm15

.Lnext:
    addq    $56, %r10
    decl    %ecx
    jnz     .Linner

    /* flat[i] = result */
    movsd   %xmm15, (%rdx,%r8,8)
    addq    $56, %r9
    incq    %r8
    cmpq    %rdi, %r8
    jne     .Louter

.Lret:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.Lc085:   .double 0.85
.Lc075:   .double 0.75
.Lc05:    .double 0.5
.Lctiny:  .double 1e-99
.Lc1:     .double 1.0

    .section .note.GNU-stack,"",@progbits
