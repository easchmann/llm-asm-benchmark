/* spark_flattening: SPARK-style flattening coefficient
 *
 *   void spark_flattening(long n, const double *q, double *flat)
 *     rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2.
 *   value v of cell i is q[7*(i+3)+v]
 *   v = 0:rho 1:u 2:v 3:w 4:p 5:gamma 6:eint
 * Cell stride = 56 bytes; cell 0 field 0 is at q + 21*8 = q + 168.
 *
 * Byte offsets relative to the field-0 address of cell j:
 *   p[j-2] = -80   p[j-1] = -24   p[j] = +32   p[j+1] = +88   p[j+2] = +144
 *   u[j-1] = -48   u[j+1] = +64   gamma[j] = +40
 *
 * flat[i] = min(1, f(i-1), f(i), f(i+1)); f(j) depends only on j, so each
 * f is computed once and reused by three output cells via a 3-stage pipeline.
 */

    .section .rodata
    .align  8
.LC_one:        .double 1.0
.LC_p85:        .double 0.85
.LC_ten:        .double 10.0            /* 1/(0.85-0.75) */
.LC_p75:        .double 0.75
.LC_two:        .double 2.0             /* 1/(0.75-0.25) */
.LC_tiny:       .double 1e-99
.LC_absmask:    .quad   0x7fffffffffffffff

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* Compute f for the cell whose field-0 address is \base; result -> \out.
   Clobbers xmm0-xmm5; reads constants from xmm8-xmm14.
   \out must not be one of xmm0-xmm5, xmm8-xmm14. */
.macro FCALC base, out
    /* d1 = |p[j+1] - p[j-1]| */
    vmovsd      88(\base), %xmm0
    vsubsd      -24(\base), %xmm0, %xmm0
    vandpd      %xmm14, %xmm0, %xmm0
    /* d2 = |p[j+2] - p[j-2]|, floored at 1e-99 */
    vmovsd      144(\base), %xmm1
    vsubsd      -80(\base), %xmm1, %xmm1
    vandpd      %xmm14, %xmm1, %xmm1
    vmaxsd      %xmm13, %xmm1, %xmm1
    /* beta = d1/max(d2,1e-99) */
    vdivsd      %xmm1, %xmm0, %xmm2
    /* z = d1/(gamma[j]*p[j])  (denominator is strictly positive) */
    vmovsd      40(\base), %xmm3
    vmulsd      32(\base), %xmm3, %xmm3
    vdivsd      %xmm3, %xmm0, %xmm3
    /* f = max(0, min(1, (0.85-beta)*10)) */
    vxorpd      %xmm5, %xmm5, %xmm5
    vsubsd      %xmm2, %xmm9, %xmm2
    vmulsd      %xmm10, %xmm2, %xmm2
    vminsd      %xmm8, %xmm2, %xmm2
    vmaxsd      %xmm5, %xmm2, %xmm2
    /* g = max(f, min(1, (0.75-z)*2)) */
    vsubsd      %xmm3, %xmm11, %xmm3
    vmulsd      %xmm12, %xmm3, %xmm3
    vminsd      %xmm8, %xmm3, %xmm3
    vmaxsd      %xmm3, %xmm2, %xmm2
    /* select: u[j+1] < u[j-1] ? g : 1.0 */
    vmovsd      64(\base), %xmm4
    vcmpltsd    -48(\base), %xmm4, %xmm4
    vblendvpd   %xmm4, %xmm2, %xmm8, \out
.endm

spark_flattening:
    testq       %rdi, %rdi
    jle         .Lret

    /* r8 = address of cell 0, field 0 */
    leaq        168(%rsi), %r8

    /* load constants */
    vmovsd      .LC_one(%rip), %xmm8
    vmovsd      .LC_p85(%rip), %xmm9
    vmovsd      .LC_ten(%rip), %xmm10
    vmovsd      .LC_p75(%rip), %xmm11
    vmovsd      .LC_two(%rip), %xmm12
    vmovsd      .LC_tiny(%rip), %xmm13
    vmovsd      .LC_absmask(%rip), %xmm14

    /* Prime the pipeline for i = 0:
         xmm6 = f(-1), xmm7 = f(0)                                  */
    leaq        -56(%r8), %rax              /* cell -1 */
    FCALC       %rax, %xmm6
    FCALC       %r8, %xmm7

    /* rcx = address of cell i+1 (starts at cell 1) */
    leaq        56(%r8), %rcx
    xorl        %eax, %eax                  /* i = 0 */

    .align      16
.Lloop:
    FCALC       %rcx, %xmm15                /* f(i+1) */

    /* m = min(1, f(i-1), f(i), f(i+1)) */
    vminsd      %xmm7, %xmm6, %xmm1
    vminsd      %xmm15, %xmm1, %xmm1
    vminsd      %xmm8, %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rax,8)

    /* shift pipeline: f(i-1) <- f(i), f(i) <- f(i+1) */
    vmovapd     %xmm7, %xmm6
    vmovapd     %xmm15, %xmm7

    addq        $56, %rcx
    addq        $1, %rax
    cmpq        %rdi, %rax
    jb          .Lloop

    vzeroupper
.Lret:
    ret

    .size   spark_flattening, .-spark_flattening
    .section .note.GNU-stack,"",@progbits
