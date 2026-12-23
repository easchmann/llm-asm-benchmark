/*
 * spark_cfldt -- CFL timestep from primitive state.
 *
 *   double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *
 * q[] holds n cells, 7 doubles per cell:
 *   0: density, 1: x-velocity, 2: y-velocity, 3: z-velocity,
 *   4: pressure, 5: gamma, 6: internal energy per unit volume
 *
 * For every cell:  a^2 = (gamma*p)/rho,  s = |u| + sqrt(a^2),
 * lambda = 1/dx,   R_i = s*lambda, and R* is the largest R_i
 * (strictly speaking: R* is updated only when cfl*R_i > cfl*R*),
 * starting from R* = 0.  Returns cfl/R* if R* != 0, else DBL_MAX.
 */

        .text
        .p2align 4
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        .cfi_startproc

        /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
        vmovsd  .Lnum_one(%rip), %xmm3
        vdivsd  %xmm0, %xmm3, %xmm2          /* lambda = 1.0/dx   */
        vmovsd  .Labs_mask(%rip), %xmm15     /* sign-bit mask     */

        vxorpd  %xmm8, %xmm8, %xmm8          /* 0.0               */
        vmovapd %xmm8, %xmm9                 /* R*   = 0          */
        vmovapd %xmm8, %xmm10                /* cR* = cfl*R* = 0  */

        testq   %rdi, %rdi
        jle     .Ldone                       /* no cells -> R* = 0 */

        .p2align 4
.Lloop:
        vmovsd  (%rsi), %xmm3                /* rho              */
        vmovsd  8(%rsi), %xmm4               /* u (x-velocity)   */
        vmovsd  32(%rsi), %xmm5              /* p                */
        vmovsd  40(%rsi), %xmm6              /* gamma            */

        vmulsd  %xmm5, %xmm6, %xmm7          /* gamma*p          */
        vdivsd  %xmm3, %xmm7, %xmm8          /* a^2 = (gamma*p)/rho */
        vsqrtsd %xmm8, %xmm8, %xmm8          /* sqrt(a^2)        */
        vandpd  %xmm15, %xmm4, %xmm4         /* |u|              */
        vaddsd  %xmm8, %xmm4, %xmm12         /* s = |u| + sqrt(a^2) */

        vmulsd  %xmm2, %xmm12, %xmm13        /* R_i = s*lambda   */
        vmulsd  %xmm1, %xmm13, %xmm14        /* cfl*R_i          */

        vucomisd %xmm10, %xmm14              /* cfl*R_i ? cfl*R* */
        jbe     .Lnext                        /* update iff strictly greater */
        vmovapd %xmm13, %xmm9                 /* R*   = R_i       */
        vmovapd %xmm14, %xmm10                /* cR*  = cfl*R_i   */
.Lnext:
        addq    $56, %rsi                     /* next cell        */
        decq    %rdi
        jnz     .Lloop

.Ldone:
        vxorpd  %xmm4, %xmm4, %xmm4          /* 0.0              */
        vucomisd %xmm4, %xmm9                 /* R* ? 0           */
        jp      .Ldivide                      /* NaN -> divide    */
        je      .Ldbmax                       /* R* == 0 -> DBL_MAX */
.Ldivide:
        vdivsd  %xmm9, %xmm1, %xmm0           /* cfl / R*         */
        ret
.Ldbmax:
        vmovsd  .Ldbl_max(%rip), %xmm0        /* DBL_MAX          */
        ret

        .cfi_endproc
        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .align 8
.Lnum_one:      .double 1.0
.Labs_mask:     .quad   0x7fffffffffffffff    /* abs for double   */
.Ldbl_max:      .quad   0x7fefffffffffffff    /* DBL_MAX          */

        .section .note.GNU-stack,"",@progbits
