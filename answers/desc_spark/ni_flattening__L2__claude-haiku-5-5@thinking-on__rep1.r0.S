/* ni_flattening: flattening coefficient for each of the n interior cells.
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * Cell i (-2 <= i <= n+1) starts at q + 56*(i+2). Within a cell, the
 * offsets are: u = 8, p = 32, gamma = 40 (bytes).
 *
 * Register use:
 *   rdi = n, rsi = q, rdx = flat, rcx = i, r8 = &cell[i]
 *   xmm1..xmm8 scratch, xmm9 = 0.5, xmm10 = 0.85-0.75,
 *   xmm11 = 1.0, xmm12 = 0.0, xmm13 = eta, xmm14 = |.| sign mask
 */

    .text
    .globl ni_flattening
    .type  ni_flattening, @function

ni_flattening:
    /* constants */
    movabs $0x7fffffffffffffff, %rax
    movq   %rax, %xmm14                 /* abs mask */
    movsd  c_eta(%rip), %xmm13          /* eta = 1e-99 */
    movsd  c_one(%rip), %xmm11          /* 1.0 */
    xorpd  %xmm12, %xmm12               /* 0.0 */
    movsd  c_085(%rip), %xmm10          /* 0.85 - 0.75 (computed as in the spec) */
    subsd  c_075(%rip), %xmm10
    movsd  c_075(%rip), %xmm9           /* 0.75 - 0.25 = 0.5 */
    subsd  c_025(%rip), %xmm9

    xorl   %ecx, %ecx                   /* i = 0 */
    leaq   112(%rsi), %r8               /* &cell[0] = q + 56*2 */
    testq  %rdi, %rdi
    jle    2f

1:
    /* dp = |p[i+1] - p[i-1]| */
    movsd  88(%r8), %xmm0               /* p[i+1] */
    subsd  -24(%r8), %xmm0              /* - p[i-1] */
    andpd  %xmm14, %xmm0
    movapd %xmm0, %xmm2                 /* keep dp */

    /* b = dp / max(eta, |p[i+2] - p[i-2]|) */
    movsd  144(%r8), %xmm1              /* p[i+2] */
    subsd  -80(%r8), %xmm1              /* - p[i-2] */
    andpd  %xmm14, %xmm1
    maxsd  %xmm13, %xmm1
    divsd  %xmm1, %xmm0                 /* xmm0 = b */

    /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
    movsd  c_085(%rip), %xmm3
    subsd  %xmm0, %xmm3
    divsd  %xmm10, %xmm3
    minsd  %xmm11, %xmm3
    maxsd  %xmm12, %xmm3                /* xmm3 = a */

    /* Z = dp / (gamma * p) */
    movsd  40(%r8), %xmm4               /* gamma */
    mulsd  32(%r8), %xmm4               /* * p   */
    movapd %xmm2, %xmm5
    divsd  %xmm4, %xmm5                 /* xmm5 = Z */

    /* g = min(1, (0.75 - Z) / (0.75 - 0.25)); f_flat = max(a, g) */
    movsd  c_075(%rip), %xmm6
    subsd  %xmm5, %xmm6
    divsd  %xmm9, %xmm6
    minsd  %xmm11, %xmm6
    maxsd  %xmm3, %xmm6                 /* xmm6 = f_flat */

    /* mask = (u[i+1] < u[i]); f = mask ? f_flat : 1.0 */
    movsd  8(%r8), %xmm7                /* u[i] */
    movsd  64(%r8), %xmm8               /* u[i+1] */
    cmpltsd %xmm7, %xmm8                /* xmm8 = (u[i+1] < u[i]) */
    andpd  %xmm8, %xmm6
    andnpd %xmm11, %xmm8                /* ~mask & 1.0 */
    orpd   %xmm8, %xmm6

    movsd  %xmm6, (%rdx,%rcx,8)        /* flat[i] = f */

    addq   $56, %r8                    /* next cell */
    incq   %rcx
    cmpq   %rdi, %rcx
    jl     1b

2:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
c_085:  .double 0.85
c_075:  .double 0.75
c_025:  .double 0.25
c_eta:  .double 1e-99
c_one:  .double 1.0

    .section .note.GNU-stack,"",@progbits
