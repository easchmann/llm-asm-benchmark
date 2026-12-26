/* spark_shockdetect: shock detection for a 1-D sweep
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q layout: 7 doubles per cell, cells -1 .. n, value v of cell i at
 *           q[7*(i+1)+v]  ->  byte offset 56*(i+1) + 8*v
 *   v = 0 density, 1 u, 2 v, 3 w, 4 pressure, 5 gamma, 6 internal energy
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
        .p2align 4
spark_shockdetect:
        /* n >= 1 is guaranteed, but be safe anyway */
        testq   %rdi, %rdi
        jle     .Ldone

        vmovsd  .Lhalf(%rip),   %xmm8     /* 0.5          */
        vmovsd  .Lmtenth(%rip), %xmm9     /* -0.1         */
        vmovsd  .Labsmask(%rip),%xmm12    /* 0x7fff...    */

        movq    %rsi, %rcx                /* rcx -> cell i-1 (i = 0) */

        /* ---- sound speed of cell -1  -> xmm1 ---------------------- */
        vmovsd  0(%rcx), %xmm3             /* rho          */
        vmaxsd  %xmm0, %xmm3, %xmm3        /* max(rho,tiny)*/
        vmovsd  32(%rcx), %xmm4            /* p            */
        vmulsd  40(%rcx), %xmm4, %xmm4     /* gamma*p      */
        vdivsd  %xmm3, %xmm4, %xmm4
        vsqrtsd %xmm4, %xmm4, %xmm1

        /* ---- sound speed of cell 0   -> xmm2 ---------------------- */
        vmovsd  56(%rcx), %xmm3
        vmaxsd  %xmm0, %xmm3, %xmm3
        vmovsd  88(%rcx), %xmm4
        vmulsd  96(%rcx), %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vsqrtsd %xmm4, %xmm4, %xmm2

        .p2align 4
.Lloop:
        /* ---- sound speed of cell i+1 -> xmm3 ---------------------- */
        vmovsd  112(%rcx), %xmm3           /* rho(i+1)     */
        vmaxsd  %xmm0, %xmm3, %xmm3
        vmovsd  144(%rcx), %xmm4           /* p(i+1)       */
        vmulsd  152(%rcx), %xmm4, %xmm4    /* gamma*p      */
        vdivsd  %xmm3, %xmm4, %xmm4
        vsqrtsd %xmm4, %xmm4, %xmm3        /* cs(i+1)      */

        /* ---- smallest sound speed of the three cells -------------- */
        vminsd  %xmm1, %xmm2, %xmm5
        vminsd  %xmm3, %xmm5, %xmm5        /* csmin        */

        /* ---- pressure test --------------------------------------- */
        vmovsd  32(%rcx),  %xmm6           /* p(i-1)       */
        vmovsd  144(%rcx), %xmm7           /* p(i+1)       */
        vsubsd  %xmm6, %xmm7, %xmm10       /* p(i+1)-p(i-1)*/
        vandpd  %xmm12, %xmm10, %xmm10     /* |dp|         */
        vmulsd  %xmm8,  %xmm10, %xmm10     /* 0.5*|dp|     */

        vminsd  %xmm6, %xmm7, %xmm11       /* min(pm,pp)   */
        vminsd  88(%rcx), %xmm11, %xmm11   /* pmin         */
        vmulsd  %xmm8, %xmm11, %xmm11      /* 0.5*pmin     */

        vucomisd %xmm11, %xmm10            /* 0.5|dp| ? 0.5*pmin */
        setae   %al                        /* cond1        */

        /* ---- velocity test ---------------------------------------- */
        vmovsd  120(%rcx), %xmm6           /* u(i+1)       */
        vsubsd  8(%rcx),   %xmm6, %xmm6    /* u(i+1)-u(i-1)*/
        vmulsd  %xmm8, %xmm6, %xmm6        /* 0.5*du       */
        vmulsd  %xmm9, %xmm5, %xmm7        /* -0.1*csmin   */

        vucomisd %xmm7, %xmm6              /* 0.5*du ? rhs */
        setbe   %r8b                       /* cond2        */

        andb    %r8b, %al
        movzbl  %al, %eax
        movq    %rax, (%rdx)

        /* ---- slide the sound-speed window ------------------------- */
        vmovapd %xmm2, %xmm1
        vmovapd %xmm3, %xmm2

        addq    $56, %rcx
        addq    $8,  %rdx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 4
.Lhalf:
        .double 0.5
.Lmtenth:
        .double -0.1
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
