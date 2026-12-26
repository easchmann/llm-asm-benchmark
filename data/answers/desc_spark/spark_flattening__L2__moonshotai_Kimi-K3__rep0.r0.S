/*
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64: rdi = n, rsi = q, rdx = flat.
 *
 * Cell c field v lives at byte offset 56*c + 168 + 8*v from q, so
 *   x-velocity: 56*c + 176
 *   pressure  : 56*c + 200
 *   gamma     : 56*c + 208
 *
 * Per cell i we evaluate f_j for j = i-1, i, i+1 (offsets -56, 0, +56
 * relative to the cell-i base pointer in %r8) and store their minimum.
 *
 * Constant register allocation (never clobbered by COMPF):
 *   xmm8  = eta = 1e-99
 *   xmm9  = 0.85
 *   xmm10 = 0.85 - 0.75   (exact double subtraction, as in C)
 *   xmm11 = 0.75
 *   xmm12 = 0.75 - 0.25 = 0.5
 *   xmm13 = 1.0
 *   xmm14 = running minimum of the three f values
 *   xmm15 = absolute-value mask (0x7fffffffffffffff)
 *
 * COMPF clobbers xmm0-xmm7 and leaves f_j in xmm5.
 */

    .text

.macro COMPF off
    /* dp = |p_{j+1} - p_{j-1}| */
    vmovsd  \off+256(%r8), %xmm0          /* p_{j+1} */
    vsubsd  \off+144(%r8), %xmm0, %xmm0   /* p_{j+1} - p_{j-1} */
    vandpd  %xmm15, %xmm0, %xmm0          /* xmm0 = dp */

    /* denom = max(eta, |p_{j+2} - p_{j-2}|) */
    vmovsd  \off+312(%r8), %xmm1          /* p_{j+2} */
    vsubsd  \off+88(%r8), %xmm1, %xmm1    /* p_{j+2} - p_{j-2} */
    vandpd  %xmm15, %xmm1, %xmm1
    vmaxsd  %xmm8, %xmm1, %xmm1           /* xmm1 = denom */

    /* b = dp / denom */
    vdivsd  %xmm1, %xmm0, %xmm3           /* xmm3 = b */

    /* Z = dp / (gamma_j * p_j) */
    vmovsd  \off+208(%r8), %xmm4          /* gamma_j */
    vmulsd  \off+200(%r8), %xmm4, %xmm4   /* gamma_j * p_j */
    vdivsd  %xmm4, %xmm0, %xmm4           /* xmm4 = Z */

    /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
    vsubsd  %xmm3, %xmm9, %xmm6           /* 0.85 - b */
    vdivsd  %xmm10, %xmm6, %xmm6          /* / (0.85-0.75) */
    vminsd  %xmm13, %xmm6, %xmm6          /* min(., 1) */
    vxorpd  %xmm7, %xmm7, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6           /* xmm6 = a */

    /* t = min(1, (0.75 - Z) / (0.75 - 0.25)) */
    vsubsd  %xmm4, %xmm11, %xmm2          /* 0.75 - Z */
    vdivsd  %xmm12, %xmm2, %xmm2          /* / 0.5 */
    vminsd  %xmm13, %xmm2, %xmm2          /* xmm2 = t */

    /* candidate = max(a, t) */
    vmaxsd  %xmm2, %xmm6, %xmm6

    /* mask = (u_{j+1} < u_{j-1}) ? all-ones : 0 */
    vmovsd  \off+232(%r8), %xmm0          /* u_{j+1} */
    vmovsd  \off+120(%r8), %xmm1          /* u_{j-1} */
    vcmpltsd %xmm1, %xmm0, %xmm0          /* xmm0 = mask */

    /* f = mask ? candidate : 1.0 */
    vandpd  %xmm0, %xmm6, %xmm6           /* candidate & mask */
    vandnpd %xmm13, %xmm0, %xmm1          /* 1.0 & ~mask */
    vorpd   %xmm1, %xmm6, %xmm5           /* xmm5 = f_j */
.endm

    .globl  spark_flattening
    .type   spark_flattening, @function
spark_flattening:
    /* load constants */
    vmovsd  eta(%rip), %xmm8              /* 1e-99 */
    vmovsd  c085(%rip), %xmm9             /* 0.85 */
    vmovsd  c075(%rip), %xmm11            /* 0.75 */
    vsubsd  %xmm11, %xmm9, %xmm10         /* d1 = 0.85 - 0.75 */
    vmovsd  c025(%rip), %xmm0             /* 0.25 */
    vsubsd  %xmm0, %xmm11, %xmm12         /* d2 = 0.75 - 0.25 = 0.5 */
    vmovsd  one(%rip), %xmm13             /* 1.0 */
    vmovdqa absmask(%rip), %xmm15

    xorl    %ecx, %ecx                    /* i = 0 */
    movq    %rsi, %r8                     /* r8 = &q[56*i bytes ...] */
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    COMPF   -56                           /* f_{i-1} -> xmm5 */
    vmovapd %xmm5, %xmm14
    COMPF   0                             /* f_i */
    vminsd  %xmm5, %xmm14, %xmm14
    COMPF   56                            /* f_{i+1} */
    vminsd  %xmm5, %xmm14, %xmm14

    vmovsd  %xmm14, (%rdx,%rcx,8)         /* flat[i] = min of the three */

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    vzeroupper
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
eta:
    .double 1e-99
c085:
    .double 0.85
c075:
    .double 0.75
c025:
    .double 0.25
one:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
