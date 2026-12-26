/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell layout: 7 doubles per cell, cell i data starts at q + 7*(i+2).
 *   +0 density, +1 u, +2 v, +3 w, +4 pressure, +5 gamma, +6 energy
 *
 * For cell i (register r8 points at its density, i.e. q + 56*(i+2)):
 *   p[i-2] = -80(r8)   p[i-1] = -24(r8)   p[i] = 32(r8)
 *   p[i+1] =  88(r8)   p[i+2] = 144(r8)
 *   u[i]   =   8(r8)   u[i+1] =  64(r8)   gamma[i] = 40(r8)
 */
    .text
    .p2align 4
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    leaq    112(%rsi), %r8          /* &q[7*(0+2)] = cell 0 block */
    xorl    %eax, %eax              /* i = 0 */

    vxorpd  %xmm15, %xmm15, %xmm15  /* 0.0 */
    vmovsd  .LCabs(%rip),  %xmm14   /* absolute-value mask */
    vmovsd  .LCtiny(%rip), %xmm13   /* 1e-99 */
    vmovsd  .LC085(%rip),  %xmm12   /* 0.85 */
    vmovsd  .LC010(%rip),  %xmm11   /* 0.10 */
    vmovsd  .LC075(%rip),  %xmm10   /* 0.75 */
    vmovsd  .LC050(%rip),  %xmm9    /* 0.50 */
    vmovsd  .LCone(%rip),  %xmm8    /* 1.0 */

    .p2align 4
0:
    /* d1 = |p[i+1] - p[i-1]| */
    vmovsd  88(%r8), %xmm0
    vsubsd  -24(%r8), %xmm0, %xmm0
    vandpd  %xmm14, %xmm0, %xmm0

    /* d2m = max(|p[i+2] - p[i-2]|, 1e-99) */
    vmovsd  144(%r8), %xmm1
    vsubsd  -80(%r8), %xmm1, %xmm1
    vandpd  %xmm14, %xmm1, %xmm1
    vmaxsd  %xmm13, %xmm1, %xmm1

    /* b = d1 / d2m */
    vdivsd  %xmm1, %xmm0, %xmm2

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    vsubsd  %xmm2, %xmm12, %xmm3
    vdivsd  %xmm11, %xmm3, %xmm3
    vmaxsd  %xmm15, %xmm3, %xmm3
    vminsd  %xmm8, %xmm3, %xmm3     /* a */

    /* z = d1 / (gamma[i] * p[i]) */
    vmovsd  40(%r8), %xmm4
    vmulsd  32(%r8), %xmm4, %xmm4
    vdivsd  %xmm4, %xmm0, %xmm5

    /* inner = max(a, min(1, (0.75 - z) / 0.50)) */
    vsubsd  %xmm5, %xmm10, %xmm6
    vdivsd  %xmm9, %xmm6, %xmm6
    vminsd  %xmm8, %xmm6, %xmm6
    vmaxsd  %xmm3, %xmm6, %xmm6     /* inner */

    /* mask = (u[i+1] < u[i]); f = mask ? inner : 1.0 */
    vmovsd  64(%r8), %xmm7
    vcmpltsd 8(%r8), %xmm7, %xmm7   /* all-ones mask where u[i+1] < u[i] */
    vandpd  %xmm7, %xmm6, %xmm6     /* inner & mask */
    vandnpd %xmm8, %xmm7, %xmm7     /* 1.0 & ~mask */
    vorpd   %xmm7, %xmm6, %xmm6     /* f */

    /* flat[i] = min(1, f) */
    vminsd  %xmm8, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx,%rax,8)

    addq    $56, %r8                /* advance one cell */
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      0b
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
.LCabs:  .quad   0x7fffffffffffffff
.LCtiny: .double 1e-99
.LC085:  .double 0.85
.LC010:  .double 0.1
.LC075:  .double 0.75
.LC050:  .double 0.5
.LCone:  .double 1.0

    .section .note.GNU-stack,"",@progbits
