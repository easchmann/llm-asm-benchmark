/* spark_flattening: SPARK-style flattening coefficient
 *
 *   void spark_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2
 *   value v of cell i is q[7*(i+3)+v]
 *   v = 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 eint
 *
 * f(j) depends only on j, and flat[i] = min(1, f(i-1), f(i), f(i+1)),
 * so f is evaluated once per j in a sliding window (j = -1 .. n).
 */

        .section .rodata
        .p2align 4
.LC_one:
        .double 1.0
.LC_p85:
        .double 0.85
.LC_p75:
        .double 0.75
.LC_p5:
        .double 0.5
.LC_tiny:
        .double 1e-99
.LC_absmask:
        .quad 0x7fffffffffffffff

        .text
        .p2align 4
        .globl spark_flattening
        .type  spark_flattening, @function

/* ---------------------------------------------------------------
 * Persistent registers:
 *   xmm8  = 1.0
 *   xmm9  = 0.85
 *   xmm10 = 0.85 - 0.75   (computed, bit-exact)
 *   xmm11 = 0.75
 *   xmm12 = 0.5           (= 0.75 - 0.25, exact)
 *   xmm13 = 1e-99
 *   xmm14 = 0.0
 *   xmm15 = abs mask
 *   xmm5  = f(j-1), xmm6 = f(j), xmm7 = f(j+1)
 * Scratch: xmm0..xmm3
 * --------------------------------------------------------------- */

/* COMPF ptr, out :  out <- f(j), where ptr = q + 56*(j+3) */
        .macro COMPF ptr, out
        vmovsd   88(\ptr), %xmm0            /* p[j+1]                   */
        vsubsd   -24(\ptr), %xmm0, %xmm0    /* p[j+1] - p[j-1]          */
        vandpd   %xmm15, %xmm0, %xmm0       /* d1                       */

        vmovsd   144(\ptr), %xmm1           /* p[j+2]                   */
        vsubsd   -80(\ptr), %xmm1, %xmm1    /* p[j+2] - p[j-2]          */
        vandpd   %xmm15, %xmm1, %xmm1       /* d2                       */
        vmaxsd   %xmm13, %xmm1, %xmm1       /* max(d2, 1e-99)           */
        vdivsd   %xmm1, %xmm0, %xmm1        /* beta                     */

        vsubsd   %xmm1, %xmm9, %xmm1        /* 0.85 - beta              */
        vdivsd   %xmm10, %xmm1, %xmm1       /* / (0.85 - 0.75)          */
        vminsd   %xmm8, %xmm1, %xmm1        /* min(1, .)                */
        vmaxsd   %xmm14, %xmm1, %xmm1       /* f = max(0, .)            */

        vmovsd   40(\ptr), %xmm2            /* gamma[j]                 */
        vmulsd   32(\ptr), %xmm2, %xmm2     /* gamma[j]*p[j]            */
        vdivsd   %xmm2, %xmm0, %xmm2        /* z                        */
        vsubsd   %xmm2, %xmm11, %xmm2       /* 0.75 - z                 */
        vdivsd   %xmm12, %xmm2, %xmm2       /* / (0.75 - 0.25)          */
        vminsd   %xmm8, %xmm2, %xmm2        /* min(1, .)                */
        vmaxsd   %xmm2, %xmm1, %xmm1        /* max(f, .)                */

        vmovsd   64(\ptr), %xmm3            /* u[j+1]                   */
        vcmpltsd -48(\ptr), %xmm3, %xmm3    /* mask = u[j+1] < u[j-1]   */
        vblendvpd %xmm3, %xmm1, %xmm8, \out /* mask ? max(f,g) : 1.0    */
        .endm

spark_flattening:
        testq   %rdi, %rdi
        jle     .Lret

        /* load constants */
        vmovsd  .LC_one(%rip), %xmm8
        vmovsd  .LC_p85(%rip), %xmm9
        vmovsd  .LC_p75(%rip), %xmm11
        vsubsd  %xmm11, %xmm9, %xmm10       /* 0.85 - 0.75, bit-exact   */
        vmovsd  .LC_p5(%rip), %xmm12
        vmovsd  .LC_tiny(%rip), %xmm13
        vxorpd  %xmm14, %xmm14, %xmm14
        vmovsd  .LC_absmask(%rip), %xmm15

        /* ptr for j = -1 :  q + 56*(-1+3) = q + 112 */
        leaq    112(%rsi), %rax

        COMPF   %rax, %xmm5                 /* f(-1) */
        addq    $56, %rax
        COMPF   %rax, %xmm6                 /* f(0)  */
        addq    $56, %rax
        COMPF   %rax, %xmm7                 /* f(1)  */

        xorl    %ecx, %ecx                  /* i = 0 */

        .p2align 4
.Lloop:
        vminsd  %xmm5, %xmm8, %xmm0         /* m = min(1, f(i-1))   */
        vminsd  %xmm6, %xmm0, %xmm0         /* m = min(m, f(i))     */
        vminsd  %xmm7, %xmm0, %xmm0         /* m = min(m, f(i+1))   */
        vmovsd  %xmm0, (%rdx,%rcx,8)

        incq    %rcx
        cmpq    %rdi, %rcx
        jae     .Lret

        vmovapd %xmm6, %xmm5
        vmovapd %xmm7, %xmm6
        addq    $56, %rax                   /* ptr for j = i+1      */
        COMPF   %rax, %xmm7
        jmp     .Lloop

.Lret:
        ret
        .size spark_flattening, .-spark_flattening

        .section .note.GNU-stack,"",@progbits
