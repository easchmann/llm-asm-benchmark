/* spark_flattening: SPARK-style flattening coefficient
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell layout: 7 doubles per cell, cell i at q + 56*(i+3)
 *   [0]=rho [1]=u [2]=v [3]=w [4]=p [5]=gamma [6]=eint
 *
 * call-id: 559990
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

/* ---------------------------------------------------------------------------
 * VALJ <out>  : compute val[j] into <out>, with %rcx = q + 56*(j+3)
 *
 * byte offsets from %rcx:
 *   p[j]    = 32      gamma[j] = 40
 *   p[j+1]  = 88      p[j-1]   = -24
 *   p[j+2]  = 144     p[j-2]   = -80
 *   u[j+1]  = 64      u[j-1]   = -48
 *
 * persistent constants:
 *   xmm9  = |mask| (abs)              xmm10 = 1e-99
 *   xmm11 = [0.85, 0.75]              xmm12 = [0.85-0.75, 0.75-0.25]
 *   xmm13 = [0.0, -inf] (low bounds)  xmm14 = [1.0, 1.0]
 * scratch: xmm0-xmm3
 * -------------------------------------------------------------------------*/
.macro  VALJ out
        /* d = |p[j+1] - p[j-1]| */
        vmovsd    88(%rcx), %xmm0
        vsubsd    -24(%rcx), %xmm0, %xmm0
        vandpd    %xmm9, %xmm0, %xmm0

        /* den = max(|p[j+2] - p[j-2]|, 1e-99) */
        vmovsd    144(%rcx), %xmm1
        vsubsd    -80(%rcx), %xmm1, %xmm1
        vandpd    %xmm9, %xmm1, %xmm1
        vmaxsd    %xmm10, %xmm1, %xmm1

        /* gp = gamma[j] * p[j] */
        vmovsd    32(%rcx), %xmm2
        vmulsd    40(%rcx), %xmm2, %xmm2

        /* one packed divide: [beta, z] = [d, d] / [den, gp] */
        vunpcklpd %xmm2, %xmm1, %xmm1          /* [den, gp]   */
        vmovddup  %xmm0, %xmm0                 /* [d, d]      */
        vdivpd    %xmm1, %xmm0, %xmm0          /* [beta, z]   */

        /* one packed divide: [(0.85-beta)/0.10 , (0.75-z)/0.50] */
        vsubpd    %xmm0, %xmm11, %xmm0
        vdivpd    %xmm12, %xmm0, %xmm0

        /* clamp: lane0 -> [0,1], lane1 -> (-inf,1] */
        vmaxpd    %xmm13, %xmm0, %xmm0
        vminpd    %xmm14, %xmm0, %xmm0

        /* candidate = max(lane0, lane1) */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vmaxsd    %xmm1, %xmm0, %xmm0

        /* select candidate if u[j+1] < u[j-1], else 1.0 */
        vmovsd    64(%rcx), %xmm3
        vcmpltsd  -48(%rcx), %xmm3, %xmm3
        vblendvpd %xmm3, %xmm0, %xmm14, \out
.endm

spark_flattening:
        testq   %rdi, %rdi
        jle     .Lret

        /* load constants */
        vmovapd .LCabs(%rip),  %xmm9
        vmovsd  .LCtiny(%rip), %xmm10
        vmovapd .LCnum(%rip),  %xmm11
        vmovapd .LCdiv(%rip),  %xmm12
        vmovapd .LClo(%rip),   %xmm13
        vmovapd .LCone(%rip),  %xmm14

        /* prime the sliding window with val[-1] and val[0] */
        leaq    112(%rsi), %rcx          /* j = -1  ->  q + 56*2 */
        VALJ    %xmm6                    /* val[i-1] */
        addq    $56, %rcx                /* j = 0 */
        VALJ    %xmm7                    /* val[i]   */

        xorl    %eax, %eax               /* i = 0 */

        .p2align 4
.Lloop:
        addq    $56, %rcx                /* j = i+1 */
        VALJ    %xmm8                    /* val[i+1] */

        vminsd  %xmm7, %xmm6, %xmm1
        vminsd  %xmm8, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)

        vmovapd %xmm7, %xmm6             /* shift window */
        vmovapd %xmm8, %xmm7

        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lloop

.Lret:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.LCnum:                                  /* [0.85, 0.75] */
        .quad   0x3FEB333333333333
        .quad   0x3FE8000000000000
.LCdiv:                                  /* [0.85-0.75 (exact), 0.75-0.25] */
        .quad   0x3FB9999999999998
        .quad   0x3FE0000000000000
.LClo:                                   /* [0.0, -inf] */
        .quad   0x0000000000000000
        .quad   0xFFF0000000000000
.LCone:                                  /* [1.0, 1.0] */
        .quad   0x3FF0000000000000
        .quad   0x3FF0000000000000
.LCabs:                                  /* sign-bit clear mask */
        .quad   0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF
.LCtiny:
        .double 1e-99

        .section .note.GNU-stack,"",@progbits
