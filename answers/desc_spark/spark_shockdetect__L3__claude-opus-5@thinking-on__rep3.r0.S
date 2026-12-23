/* spark_shockdetect: shock detection for 7-variable primitive state
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q (base = cell -1), xmm0 = tiny, rdx = shock
 *
 * Cell i (i = -1 .. n) lives at q + 56*(i+1):
 *   +0 density, +8 u, +16 v, +24 w, +32 pressure, +40 gamma, +48 eint
 *
 * shock[i] = (0.5*|p(i+1)-p(i-1)| >= 0.5*min(p(i-1),p(i),p(i+1))) &&
 *            (0.5*(u(i+1)-u(i-1)) <= -0.1*min(c(i-1),c(i),c(i+1)))
 * with c = sqrt(gamma*p/max(rho,tiny))
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect,@function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        vmovapd %xmm0, %xmm7                    /* xmm7 = tiny            */
        vmovsd  .LChalf(%rip), %xmm8            /* xmm8 = 0.5             */
        vmovsd  .LCmp1(%rip), %xmm9             /* xmm9 = -0.1            */
        vmovapd .LCabs(%rip), %xmm10            /* xmm10 = abs mask       */

        movq    %rsi, %r8                       /* r8 -> cell (i-1), i=0  */

        /* ---- sound speed of cell -1  -> xmm3 ---- */
        vmovsd  0(%rsi), %xmm1
        vmaxsd  %xmm7, %xmm1, %xmm1             /* max(rho,tiny)          */
        vmovsd  32(%rsi), %xmm2                 /* p                      */
        vmulsd  40(%rsi), %xmm2, %xmm2          /* gamma*p                */
        vdivsd  %xmm1, %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm3

        /* ---- sound speed of cell 0 -> xmm4 ---- */
        vmovsd  56(%rsi), %xmm1
        vmaxsd  %xmm7, %xmm1, %xmm1
        vmovsd  88(%rsi), %xmm2
        vmulsd  96(%rsi), %xmm2, %xmm2
        vdivsd  %xmm1, %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm4

        .p2align 4
.Lloop:
        /* ---- sound speed of cell i+1 -> xmm5 ---- */
        vmovsd  112(%r8), %xmm1                 /* rho(i+1)               */
        vmaxsd  %xmm7, %xmm1, %xmm1
        vmovsd  144(%r8), %xmm2                 /* p(i+1)                 */
        vmulsd  152(%r8), %xmm2, %xmm2          /* gamma(i+1)*p(i+1)      */
        vdivsd  %xmm1, %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm5

        /* ---- cmin = min(c(i-1), c(i), c(i+1)) ---- */
        vminsd  %xmm4, %xmm3, %xmm6
        vminsd  %xmm5, %xmm6, %xmm6

        /* ---- pressure test ---- */
        vmovsd  32(%r8), %xmm0                  /* p(i-1)                 */
        vmovsd  88(%r8), %xmm1                  /* p(i)                   */
        vmovsd  144(%r8), %xmm2                 /* p(i+1)                 */
        vminsd  %xmm1, %xmm0, %xmm11
        vminsd  %xmm2, %xmm11, %xmm11           /* pmin                   */
        vsubsd  %xmm0, %xmm2, %xmm12            /* p(i+1)-p(i-1)          */
        vandpd  %xmm10, %xmm12, %xmm12          /* |dp|                   */
        vmulsd  %xmm8, %xmm12, %xmm12           /* 0.5*|dp|               */
        vmulsd  %xmm8, %xmm11, %xmm11           /* 0.5*pmin               */

        xorl    %eax, %eax
        vcomisd %xmm11, %xmm12                  /* CF if 0.5|dp| < .5pmin */
        jb      .Lstore

        /* ---- velocity test ---- */
        vmovsd  8(%r8), %xmm0                   /* u(i-1)                 */
        vmovsd  120(%r8), %xmm1                 /* u(i+1)                 */
        vsubsd  %xmm0, %xmm1, %xmm1             /* du                     */
        vmulsd  %xmm8, %xmm1, %xmm1             /* 0.5*du                 */
        vmulsd  %xmm9, %xmm6, %xmm6             /* -0.1*cmin              */
        vcomisd %xmm1, %xmm6                    /* CF if rhs < 0.5*du     */
        jb      .Lstore

        movl    $1, %eax

.Lstore:
        movq    %rax, (%rdx)
        addq    $8, %rdx
        addq    $56, %r8
        vmovapd %xmm4, %xmm3                    /* shift window          */
        vmovapd %xmm5, %xmm4
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect,.-spark_shockdetect

        .section .rodata
        .p2align 4
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LChalf:
        .double 0.5
.LCmp1:
        .double -0.1

        .section .note.GNU-stack,"",@progbits
