/* call-id: 420698
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q layout: 7 doubles per cell, cells -1 .. n, value v of cell i at q[7*(i+1)+v]
 *   0:rho 1:u 2:v 3:w 4:p 5:gamma 6:eint
 *
 * base pointer r8 = q + 56*i  ->  cell i-1 ; cell i at +56 ; cell i+1 at +112
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        test    %rdi, %rdi
        jle     .Lret

        /* constants */
        vmovsd  .LChalf(%rip), %xmm15           /* 0.5                     */
        vmovsd  .LCmtenth(%rip), %xmm14         /* -0.1                    */
        vmovsd  .LCabs(%rip), %xmm13            /* 0x7fffffffffffffff      */

        movq    %rsi, %r8                       /* r8 = &cell(-1)          */

        /* ---- prime the window: p and c^2-argument of cells -1 and 0 ---- */
        vmovsd  32(%rsi), %xmm1                 /* xmm1 = p(i-1)           */
        vmovsd  88(%rsi), %xmm2                 /* xmm2 = p(i)             */

        vmovsd  (%rsi), %xmm3                   /* rho(-1)                 */
        vmaxsd  %xmm0, %xmm3, %xmm3             /* max(rho,tiny)           */
        vmovsd  40(%rsi), %xmm5                 /* gamma(-1)               */
        vmulsd  %xmm1, %xmm5, %xmm5             /* gamma*p                 */
        vdivsd  %xmm3, %xmm5, %xmm3             /* xmm3 = a(i-1)           */

        vmovsd  56(%rsi), %xmm4                 /* rho(0)                  */
        vmaxsd  %xmm0, %xmm4, %xmm4
        vmovsd  96(%rsi), %xmm5                 /* gamma(0)                */
        vmulsd  %xmm2, %xmm5, %xmm5
        vdivsd  %xmm4, %xmm5, %xmm4             /* xmm4 = a(i)             */

        .p2align 4
.Lloop:
        /* ---- new right cell: p(i+1) and a(i+1) ---- */
        vmovsd  144(%r8), %xmm5                 /* p(i+1)                  */
        vmovsd  112(%r8), %xmm6                 /* rho(i+1)                */
        vmaxsd  %xmm0, %xmm6, %xmm6             /* max(rho,tiny)           */
        vmovsd  152(%r8), %xmm7                 /* gamma(i+1)              */
        vmulsd  %xmm5, %xmm7, %xmm7             /* gamma*p                 */
        vdivsd  %xmm6, %xmm7, %xmm6             /* xmm6 = a(i+1)           */

        /* ---- condition 1: 0.5*|p(i+1)-p(i-1)| >= 0.5*min(p) ---- */
        vminsd  %xmm2, %xmm1, %xmm8
        vminsd  %xmm5, %xmm8, %xmm8             /* min pressure            */
        vmulsd  %xmm15, %xmm8, %xmm8            /* 0.5*minp                */

        vsubsd  %xmm1, %xmm5, %xmm9             /* p(i+1)-p(i-1)           */
        vandpd  %xmm13, %xmm9, %xmm9            /* |dp|                    */
        vmulsd  %xmm15, %xmm9, %xmm9            /* 0.5*|dp|                */

        xorl    %eax, %eax
        vcomisd %xmm8, %xmm9                    /* 0.5|dp| ? 0.5*minp      */
        jb      .Lstore                         /* below -> not a shock    */

        /* ---- condition 2: 0.5*(u(i+1)-u(i-1)) <= -0.1*min(c) ---- */
        vminsd  %xmm4, %xmm3, %xmm10
        vminsd  %xmm6, %xmm10, %xmm10           /* min(gamma*p/rho)        */
        vsqrtsd %xmm10, %xmm10, %xmm10          /* = min sound speed       */
        vmulsd  %xmm14, %xmm10, %xmm10          /* -0.1*cmin               */

        vmovsd  120(%r8), %xmm12                /* u(i+1)                  */
        vsubsd  8(%r8), %xmm12, %xmm12          /* u(i+1)-u(i-1)           */
        vmulsd  %xmm15, %xmm12, %xmm12          /* 0.5*du                  */

        vcomisd %xmm12, %xmm10                  /* -0.1cmin ? 0.5du        */
        setae   %al                             /* 1 iff 0.5du <= -0.1cmin */

.Lstore:
        movq    %rax, (%rdx)
        addq    $8, %rdx
        addq    $56, %r8

        /* ---- slide the window ---- */
        vmovapd %xmm2, %xmm1                    /* p(i-1) <- p(i)          */
        vmovapd %xmm5, %xmm2                    /* p(i)   <- p(i+1)        */
        vmovapd %xmm4, %xmm3                    /* a(i-1) <- a(i)          */
        vmovapd %xmm6, %xmm4                    /* a(i)   <- a(i+1)        */

        decq    %rdi
        jnz     .Lloop

.Lret:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 3
.LChalf:
        .double 0.5
.LCmtenth:
        .double -0.1
.LCabs:
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
