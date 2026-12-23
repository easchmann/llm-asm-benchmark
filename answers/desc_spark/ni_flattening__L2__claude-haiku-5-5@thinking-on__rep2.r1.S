/* ni_flattening: flattening coefficients for n cells (x86-64, SysV, GNU as, AT&T)
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * Cell k (k = -2..n+1) occupies q[7*(k+2) .. 7*(k+2)+6]:
 *   +0 density, +8 u, +16 v, +24 w, +32 pressure, +40 gamma, +48 energy.
 *
 * Scalar SSE2 implementation. Uses only xmm0-xmm14 and r8/rcx; no calls,
 * no stack frame.
 */

    .text
    .globl ni_flattening
    .type  ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Loop-invariant constants */
    movsd   .Lc085(%rip), %xmm12
    subsd   .Lc075(%rip), %xmm12        /* den = 0.85 - 0.75 (computed as in C) */
    movsd   .Lone(%rip), %xmm13         /* 1.0 */
    xorpd   %xmm14, %xmm14              /* 0.0 */

    xorl    %ecx, %ecx                  /* i = 0 */
    leaq    112(%rsi), %r8              /* r8 = &q[7*(i+2)] */

.Lloop:
    /* dp = |p(i+1) - p(i-1)| */
    movsd   88(%r8), %xmm0              /* p(i+1) */
    subsd   -24(%r8), %xmm0             /* - p(i-1) */
    andpd   .Labs(%rip), %xmm0
    movapd  %xmm0, %xmm8                /* xmm8 = dp */

    /* d2 = max(eta, |p(i+2) - p(i-2)|) */
    movsd   144(%r8), %xmm2             /* p(i+2) */
    subsd   -80(%r8), %xmm2             /* - p(i-2) */
    andpd   .Labs(%rip), %xmm2
    maxsd   .Leta(%rip), %xmm2          /* d2 > eta ? d2 : eta */

    /* b = dp / d2 */
    movapd  %xmm8, %xmm4
    divsd   %xmm2, %xmm4                /* xmm4 = b */

    /* a = max(0, min(1, (0.85 - b) / den)) */
    movsd   .Lc085(%rip), %xmm5
    subsd   %xmm4, %xmm5                /* 0.85 - b */
    divsd   %xmm12, %xmm5
    minsd   %xmm13, %xmm5               /* min(xmm5, 1) */
    maxsd   %xmm14, %xmm5               /* max(xmm5, 0) -> a in xmm5 */

    /* Z = dp / (gamma * p) */
    movsd   32(%r8), %xmm6              /* p(i) */
    mulsd   40(%r8), %xmm6              /* * gamma(i) */
    movapd  %xmm8, %xmm7
    divsd   %xmm6, %xmm7                /* xmm7 = Z */

    /* t = max(a, min(1, (0.75 - Z) / 0.5)); (x/0.5 == x+x exactly) */
    movsd   .Lc075(%rip), %xmm6
    subsd   %xmm7, %xmm6                /* 0.75 - Z */
    addsd   %xmm6, %xmm6                /* / 0.5 */
    minsd   %xmm13, %xmm6               /* min(xmm6, 1) */
    maxsd   %xmm5, %xmm6                /* max(xmm6, a) -> f candidate in xmm6 */

    /* if u(i+1) < u(i): keep candidate, else f = 1 */
    movsd   64(%r8), %xmm7              /* u(i+1) */
    ucomisd 8(%r8), %xmm7               /* compare u(i+1) with u(i) */
    jp      .Lset_one                   /* unordered (NaN): not "<" */
    jae     .Lset_one                   /* CF = 0: u(i+1) >= u(i) */
    jmp     .Lstore

.Lset_one:
    movsd   .Lone(%rip), %xmm6

.Lstore:
    movsd   %xmm6, (%rdx,%rcx,8)        /* flat[i] = f */

    addq    $56, %r8                    /* next cell */
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff   /* sign-bit mask for |x| */
    .align 8
.Leta:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
