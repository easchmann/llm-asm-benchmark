    .text
    .globl  spark_weno
    .type   spark_weno, @function

/*  void spark_weno(long n,              %rdi
 *                  const double *q,     %rsi
 *                  const double *flat,  %rdx
 *                  double smalldens,    %xmm0
 *                  double smallpres,    %xmm1
 *                  double *qm,          %rcx
 *                  double *qp)          %r8
 *
 *  Each cell is handled with two 256-bit passes over the 7 variables:
 *  variables 0..3 and variables 3..6 (variable 3 is simply recomputed
 *  bit-identically and rewritten).
 *
 *  %ymm14 = [smalldens, -inf, -inf, -inf]   floor vector for pass v=0
 *  %ymm15 = [-inf, smallpres, -inf, -inf]   floor vector for pass v=3
 */

.macro WENO voff, mx
        /* ---------------- stencil ---------------- */
        vmovupd \voff+0(%rsi),   %ymm0          /* a = q[i-2] */
        vmovupd \voff+56(%rsi),  %ymm1          /* b = q[i-1] */
        vmovupd \voff+112(%rsi), %ymm2          /* c = q[i]   */
        vmovupd \voff+168(%rsi), %ymm3          /* d = q[i+1] */
        vmovupd \voff+224(%rsi), %ymm4          /* e = q[i+2] */

        /* ---------------- beta1 -> ymm5 ---------------- */
        vaddpd  %ymm1, %ymm1, %ymm8             /* 2b      */
        vsubpd  %ymm8, %ymm0, %ymm8             /* a-2b    */
        vaddpd  %ymm2, %ymm8, %ymm8             /* a-2b+c  */
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  C1312(%rip), %ymm8, %ymm8
        vmulpd  C4(%rip), %ymm1, %ymm9          /* 4b      */
        vsubpd  %ymm9, %ymm0, %ymm9             /* a-4b    */
        vmulpd  C3(%rip), %ymm2, %ymm10         /* 3c      */
        vaddpd  %ymm10, %ymm9, %ymm9            /* a-4b+3c */
        vmulpd  %ymm9, %ymm9, %ymm9
        vmulpd  C14(%rip), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm5

        /* ---------------- beta2 -> ymm6 ---------------- */
        vaddpd  %ymm2, %ymm2, %ymm8             /* 2c      */
        vsubpd  %ymm8, %ymm1, %ymm8             /* b-2c    */
        vaddpd  %ymm3, %ymm8, %ymm8             /* b-2c+d  */
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  C1312(%rip), %ymm8, %ymm8
        vsubpd  %ymm3, %ymm1, %ymm9             /* b-d     */
        vmulpd  %ymm9, %ymm9, %ymm9
        vmulpd  C14(%rip), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm6

        /* ---------------- beta3 -> ymm7 ---------------- */
        vaddpd  %ymm3, %ymm3, %ymm8             /* 2d      */
        vsubpd  %ymm8, %ymm2, %ymm8             /* c-2d    */
        vaddpd  %ymm4, %ymm8, %ymm8             /* c-2d+e  */
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  C1312(%rip), %ymm8, %ymm8
        vmulpd  C3(%rip), %ymm2, %ymm9          /* 3c      */
        vmulpd  C4(%rip), %ymm3, %ymm10         /* 4d      */
        vsubpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm4, %ymm9, %ymm9             /* 3c-4d+e */
        vmulpd  %ymm9, %ymm9, %ymm9
        vmulpd  C14(%rip), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm7

        /* ------ tau5 and r_k = 1 + tau5/(beta_k+eps) ------ */
        vsubpd  %ymm7, %ymm5, %ymm8
        vandpd  CABS(%rip), %ymm8, %ymm8        /* tau5 */
        vaddpd  CEPS(%rip), %ymm5, %ymm5
        vaddpd  CEPS(%rip), %ymm6, %ymm6
        vaddpd  CEPS(%rip), %ymm7, %ymm7
        vdivpd  %ymm5, %ymm8, %ymm5
        vdivpd  %ymm6, %ymm8, %ymm6
        vdivpd  %ymm7, %ymm8, %ymm7
        vmovapd C1(%rip), %ymm13
        vaddpd  %ymm13, %ymm5, %ymm5            /* r1 */
        vaddpd  %ymm13, %ymm6, %ymm6            /* r2 */
        vaddpd  %ymm13, %ymm7, %ymm7            /* r3 */

        /* ---------------- alphas / sums ---------------- */
        vmulpd  G1(%rip), %ymm5, %ymm8          /* alpha+_1 = 0.1 r1 */
        vmulpd  G3(%rip), %ymm5, %ymm10         /* alpha-_1 = 0.3 r1 */
        vmulpd  G3(%rip), %ymm7, %ymm9          /* alpha+_3 = 0.3 r3 */
        vmulpd  G1(%rip), %ymm7, %ymm11         /* alpha-_3 = 0.1 r3 */
        vmulpd  G6(%rip), %ymm6, %ymm12         /* alpha_2  = 0.6 r2 */
        vaddpd  %ymm12, %ymm8, %ymm5
        vaddpd  %ymm9, %ymm5, %ymm5             /* sum+ */
        vaddpd  %ymm12, %ymm10, %ymm6
        vaddpd  %ymm11, %ymm6, %ymm6            /* sum- */

        /* -------- plus side numerator -> ymm8 -------- */
        vmulpd  C13(%rip), %ymm0, %ymm7
        vmulpd  C76(%rip), %ymm1, %ymm13
        vsubpd  %ymm13, %ymm7, %ymm7
        vmulpd  C116(%rip), %ymm2, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7            /* P1 */
        vmulpd  %ymm8, %ymm7, %ymm8

        vmulpd  C56(%rip), %ymm2, %ymm7
        vmulpd  C16(%rip), %ymm1, %ymm13
        vsubpd  %ymm13, %ymm7, %ymm7
        vmulpd  C13(%rip), %ymm3, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7            /* P2 */
        vmulpd  %ymm12, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm8, %ymm8

        vmulpd  C13(%rip), %ymm2, %ymm7
        vmulpd  C56(%rip), %ymm3, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7
        vmulpd  C16(%rip), %ymm4, %ymm13
        vsubpd  %ymm13, %ymm7, %ymm7            /* P3 */
        vmulpd  %ymm9, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm8, %ymm8

        /* -------- minus side numerator -> ymm10 -------- */
        vmulpd  C56(%rip), %ymm1, %ymm7
        vmulpd  C16(%rip), %ymm0, %ymm13
        vsubpd  %ymm13, %ymm7, %ymm7
        vmulpd  C13(%rip), %ymm2, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7            /* M1 */
        vmulpd  %ymm10, %ymm7, %ymm10

        vmulpd  C13(%rip), %ymm1, %ymm7
        vmulpd  C56(%rip), %ymm2, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7
        vmulpd  C16(%rip), %ymm3, %ymm13
        vsubpd  %ymm13, %ymm7, %ymm7            /* M2 */
        vmulpd  %ymm12, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm10, %ymm10

        vmulpd  C116(%rip), %ymm2, %ymm7
        vmulpd  C76(%rip), %ymm3, %ymm13
        vsubpd  %ymm13, %ymm7, %ymm7
        vmulpd  C13(%rip), %ymm4, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7            /* M3 */
        vmulpd  %ymm11, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm10, %ymm10

        /* -------- normalise and flatten -------- */
        vdivpd  %ymm5, %ymm8, %ymm8             /* sum om+ P */
        vdivpd  %ymm6, %ymm10, %ymm10           /* sum om- M */
        vbroadcastsd (%rdx), %ymm3              /* f */
        vmovapd C1(%rip), %ymm4
        vsubpd  %ymm3, %ymm4, %ymm4             /* 1-f */
        vmulpd  %ymm2, %ymm4, %ymm4             /* (1-f) q_i */
        vmulpd  %ymm3, %ymm8, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8             /* u+ */
        vmulpd  %ymm3, %ymm10, %ymm10
        vaddpd  %ymm4, %ymm10, %ymm10           /* u- */

        /* -------- monotonicity test -------- */
        vsubpd  %ymm2, %ymm8, %ymm7             /* u+ - q */
        vsubpd  %ymm10, %ymm2, %ymm13           /* q - u- */
        vmulpd  %ymm13, %ymm7, %ymm7
        vxorpd  %ymm13, %ymm13, %ymm13
        vcmppd  $2, %ymm13, %ymm7, %ymm7        /* product <= 0 ? */
        vblendvpd %ymm7, %ymm2, %ymm8, %ymm8
        vblendvpd %ymm7, %ymm2, %ymm10, %ymm10

        /* -------- floors and store -------- */
        vmaxpd  \mx, %ymm8, %ymm8
        vmaxpd  \mx, %ymm10, %ymm10
        vmovupd %ymm8, \voff(%r8)
        vmovupd %ymm10, \voff(%rcx)
.endm

    .align  16
spark_weno:
        testq   %rdi, %rdi
        jle     .Lret

        /* ymm14 = [smalldens, -inf, -inf, -inf] */
        vmovapd MINF(%rip), %ymm14
        vblendpd $1, %ymm0, %ymm14, %ymm14
        /* ymm15 = [-inf, smallpres, -inf, -inf] */
        vunpcklpd %xmm1, %xmm1, %xmm2
        vmovapd MINF(%rip), %ymm15
        vblendpd $2, %ymm2, %ymm15, %ymm15

        .align 16
.Lloop:
        WENO 0,  %ymm14
        WENO 24, %ymm15

        addq    $56, %rsi
        addq    $8,  %rdx
        addq    $56, %rcx
        addq    $56, %r8
        decq    %rdi
        jnz     .Lloop

.Lret:
        vzeroupper
        ret
        .size   spark_weno, .-spark_weno

    .section .rodata
    .align  32
C1:     .double 1.0, 1.0, 1.0, 1.0
C3:     .double 3.0, 3.0, 3.0, 3.0
C4:     .double 4.0, 4.0, 4.0, 4.0
C14:    .double 0.25, 0.25, 0.25, 0.25
C13:    .double 0.333333333333333333333, 0.333333333333333333333, 0.333333333333333333333, 0.333333333333333333333
C16:    .double 0.166666666666666666667, 0.166666666666666666667, 0.166666666666666666667, 0.166666666666666666667
C56:    .double 0.833333333333333333333, 0.833333333333333333333, 0.833333333333333333333, 0.833333333333333333333
C76:    .double 1.166666666666666666667, 1.166666666666666666667, 1.166666666666666666667, 1.166666666666666666667
C116:   .double 1.833333333333333333333, 1.833333333333333333333, 1.833333333333333333333, 1.833333333333333333333
C1312:  .double 1.083333333333333333333, 1.083333333333333333333, 1.083333333333333333333, 1.083333333333333333333
CEPS:   .double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
G1:     .double 0.1, 0.1, 0.1, 0.1
G3:     .double 0.3, 0.3, 0.3, 0.3
G6:     .double 0.6, 0.6, 0.6, 0.6
CABS:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
MINF:   .quad   0xfff0000000000000, 0xfff0000000000000, 0xfff0000000000000, 0xfff0000000000000
