/* spark_flattening: SPARK/PPM-style flattening coefficient
 *
 *   void spark_flattening(long n, const double *q, double *flat)
 *
 *   q holds n+6 cells (-3 .. n+2), 7 doubles per cell:
 *      0: density, 1: u_x, 2: u_y, 3: u_z, 4: pressure, 5: gamma, 6: eint
 *      value v of cell i is q[7*(i+3)+v]
 *
 *   For j = i-1, i, i+1:
 *      d     = |p[j+1] - p[j-1]|
 *      denom = max(|p[j+2] - p[j-2]|, 1e-99)
 *      beta  = d / denom
 *      z     = d / (gamma[j] * p[j])
 *      if (u[j+1] < u[j-1])
 *          val = max( clamp((0.85-beta)/(0.85-0.75), 0, 1),
 *                     min((0.75-z)/(0.75-0.25), 1) )
 *      else
 *          val = 1
 *   flat[i] = min(val(i-1), val(i), val(i+1))
 *
 * x86-64 System V, SSE2/AVX (no AVX-512).
 *
 * Register usage:
 *   rdi = n, rsi = q, rdx = flat
 *   rax = address of cell j  (= q + 56*(j+3))
 *   rcx = loop index i
 *   xmm10 = |mask|, xmm11 = 1e-99, xmm12 = [0.85, 0.75],
 *   xmm13 = [0.85-0.75, 0.5], xmm14 = 0.0, xmm15 = [1.0, 1.0]
 *   xmm8/xmm9 = val(i-1), val(i); xmm5 = val(i+1)
 */

    .text
    .p2align 4
    .globl  spark_flattening
    .type   spark_flattening, @function

/* Compute val(j) for the cell whose base address is in %rax, result in \out.
 * The two divisions are packed:  [beta, z] = [d, d] / [denom, gamma*p]
 * and                            [a, b]    = ([0.85,0.75]-[beta,z]) / [0.1-, 0.5]
 * Clobbers xmm1, xmm2, xmm3, xmm4, xmm6 (and \out).
 */
.macro CALCVAL out
    /* d = |p[j+1] - p[j-1]|, broadcast to both lanes */
    vmovsd    88(%rax), %xmm1            /* p[j+1]            */
    vsubsd    -24(%rax), %xmm1, %xmm1    /* p[j+1] - p[j-1]   */
    vandpd    %xmm10, %xmm1, %xmm1       /* d                 */
    vmovddup  %xmm1, %xmm2               /* [d, d]            */

    /* denom = max(|p[j+2] - p[j-2]|, 1e-99) */
    vmovsd    144(%rax), %xmm3           /* p[j+2]            */
    vsubsd    -80(%rax), %xmm3, %xmm3    /* p[j+2] - p[j-2]   */
    vandpd    %xmm10, %xmm3, %xmm3
    vmaxsd    %xmm11, %xmm3, %xmm3       /* denom             */

    /* gamma[j] * p[j] */
    vmovsd    32(%rax), %xmm4            /* p[j]              */
    vmulsd    40(%rax), %xmm4, %xmm4     /* gamma[j]*p[j]     */

    vunpcklpd %xmm4, %xmm3, %xmm3        /* [denom, gamma*p]  */
    vdivpd    %xmm3, %xmm2, %xmm2        /* [beta, z]         */

    /* [(0.85-beta)/(0.85-0.75), (0.75-z)/0.5] */
    vsubpd    %xmm2, %xmm12, %xmm2
    vdivpd    %xmm13, %xmm2, %xmm2

    /* clamp low lane to [0,1]; high lane: lower clamp is harmless
       because the low lane is already >= 0 and we take the maximum */
    vmaxpd    %xmm14, %xmm2, %xmm2
    vminpd    %xmm15, %xmm2, %xmm2

    /* val = max(low, high) */
    vunpckhpd %xmm2, %xmm2, %xmm1
    vmaxsd    %xmm1, %xmm2, %xmm2

    /* select: (u[j+1] < u[j-1]) ? val : 1.0 */
    vmovsd    64(%rax), %xmm6            /* u[j+1]            */
    vcmpsd    $1, -48(%rax), %xmm6, %xmm6/* u[j+1] < u[j-1]   */
    vblendvpd %xmm6, %xmm2, %xmm15, \out
.endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* load constants */
    vmovapd .LABSM(%rip), %xmm10
    vmovsd  .LTINY(%rip), %xmm11
    vmovapd .LC8575(%rip), %xmm12
    vmovapd .LCDEN(%rip), %xmm13
    vxorpd  %xmm14, %xmm14, %xmm14
    vmovapd .LONES(%rip), %xmm15

    /* val(-1) : cell -1 base = q + 56*(-1+3) = q + 112 */
    leaq    112(%rsi), %rax
    CALCVAL %xmm8

    /* val(0) */
    addq    $56, %rax
    CALCVAL %xmm9

    /* start of loop: rax points at cell j = 1 (= i+1 for i = 0) */
    addq    $56, %rax
    xorl    %ecx, %ecx

    .p2align 4
.Lloop:
    CALCVAL %xmm5                        /* val(i+1) */
    vminsd  %xmm9, %xmm8, %xmm7          /* min(val(i-1), val(i)) */
    vminsd  %xmm5, %xmm7, %xmm7          /* min of three          */
    vmovsd  %xmm7, (%rdx,%rcx,8)
    vmovapd %xmm9, %xmm8                 /* shift window */
    vmovapd %xmm5, %xmm9
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.LABSM:                 /* absolute-value mask */
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC8575:                /* [0.85, 0.75] */
    .double 0.85
    .double 0.75
.LCDEN:                 /* [ (double)0.85-(double)0.75 , 0.75-0.25 ] */
    .quad   0x3fb9999999999998          /* 0.09999999999999998 */
    .double 0.5
.LONES:
    .double 1.0
    .double 1.0
.LTINY:
    .double 1e-99

    .section .note.GNU-stack,"",@progbits
