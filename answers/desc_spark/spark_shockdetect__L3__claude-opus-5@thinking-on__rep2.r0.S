/* spark_shockdetect: shock detection for the SPARK hydro state array
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q holds n+2 cells (-1 .. n), 7 doubles each:
 *   +0  density
 *   +8  x-velocity
 *   +16 y-velocity
 *   +24 z-velocity
 *   +32 pressure
 *   +40 gamma
 *   +48 internal energy
 * cell i lives at q + 56*(i+1).
 *
 * shock[i] = (0.5*|p(i+1)-p(i-1)| >= 0.5*min(p(i-1),p(i),p(i+1)))
 *          && (0.5*(u(i+1)-u(i-1)) <= -0.1*min(c(i-1),c(i),c(i+1)))
 * with c = sqrt(gamma*p/max(rho,tiny)).
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        test    %rdi, %rdi
        jle     .Ldone

        movapd  %xmm0, %xmm15               /* tiny                      */
        movsd   .Lhalf(%rip), %xmm14        /* 0.5                       */
        movsd   .Lmtenth(%rip), %xmm13      /* -0.1                      */
        movapd  .Labsmask(%rip), %xmm12     /* sign-bit clear mask       */

        xorl    %ecx, %ecx                  /* i = 0                     */
        movq    %rsi, %rax                  /* base -> cell i-1          */

        .p2align 4
.Lloop:
        /* ---- pressures of cells i-1, i, i+1 ---- */
        movsd   32(%rax), %xmm1             /* pm */
        movsd   88(%rax), %xmm2             /* p0 */
        movsd   144(%rax), %xmm3            /* pp */

        /* pressure jump test */
        movapd  %xmm1, %xmm4
        minsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4                /* pmin                      */
        mulsd   %xmm14, %xmm4               /* 0.5*pmin                  */

        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5                /* pp - pm                   */
        andpd   %xmm12, %xmm5               /* |pp - pm|                 */
        mulsd   %xmm14, %xmm5               /* 0.5*|pp - pm|             */

        /* ---- squared sound speeds: gamma*p/max(rho,tiny) ---- */
        movsd   (%rax), %xmm6               /* rho(i-1)                  */
        maxsd   %xmm15, %xmm6
        mulsd   40(%rax), %xmm1             /* gm*pm                     */
        divsd   %xmm6, %xmm1                /* cm^2                      */

        movsd   56(%rax), %xmm6             /* rho(i)                    */
        maxsd   %xmm15, %xmm6
        mulsd   96(%rax), %xmm2             /* g0*p0                     */
        divsd   %xmm6, %xmm2                /* c0^2                      */

        movsd   112(%rax), %xmm6            /* rho(i+1)                  */
        maxsd   %xmm15, %xmm6
        mulsd   152(%rax), %xmm3            /* gp*pp                     */
        divsd   %xmm6, %xmm3                /* cp^2                      */

        minsd   %xmm2, %xmm1
        minsd   %xmm3, %xmm1                /* min of squares            */
        sqrtsd  %xmm1, %xmm1                /* cmin (sqrt is monotone)   */
        mulsd   %xmm13, %xmm1               /* -0.1*cmin                 */

        /* velocity convergence test */
        movsd   120(%rax), %xmm7            /* u(i+1)                    */
        subsd   8(%rax), %xmm7              /* u(i+1) - u(i-1)           */
        mulsd   %xmm14, %xmm7               /* 0.5*(du)                  */

        /* combine */
        ucomisd %xmm4, %xmm5                /* 0.5*|dp| >= 0.5*pmin ?    */
        setae   %r8b
        ucomisd %xmm7, %xmm1                /* -0.1*cmin >= 0.5*du ?     */
        setae   %r9b
        andb    %r9b, %r8b
        movzbl  %r8b, %r8d
        movq    %r8, (%rdx,%rcx,8)

        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 4
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lhalf:
        .double 0.5
.Lmtenth:
        .double -0.1

        .section .note.GNU-stack,"",@progbits
