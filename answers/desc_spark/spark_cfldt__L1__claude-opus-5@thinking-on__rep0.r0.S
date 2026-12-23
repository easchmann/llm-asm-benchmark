/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * q layout: 7 doubles per cell: [rho, ux, uy, uz, p, gamma, eint]
 *
 * maxs = max_i ( |ux[i]| + sqrt(gamma[i]*p[i]/rho[i]) )
 * maxrate = maxs * (1/dx)          (monotone in maxs, so hoisting is exact)
 * return (maxrate != 0) ? cfl/maxrate : DBL_MAX
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt,@function
        .p2align 4
spark_cfldt:
        vxorpd          %xmm2, %xmm2, %xmm2     /* running max (ymm2) = 0 */
        vpcmpeqd        %ymm7, %ymm7, %ymm7
        vpsrlq          $1, %ymm7, %ymm7        /* 0x7fffffffffffffff x4 : abs mask */

        mov             %rdi, %rcx
        sub             $4, %rcx
        jb              .Ltail

        .p2align 4
.Lloop4:
        /* ---- load [rho,ux] pairs of 4 consecutive cells (stride 56 bytes) ---- */
        vmovupd         0(%rsi),   %xmm3        /* rho0, u0 */
        vmovupd         56(%rsi),  %xmm4        /* rho1, u1 */
        vmovupd         112(%rsi), %xmm5        /* rho2, u2 */
        vmovupd         168(%rsi), %xmm6        /* rho3, u3 */
        vunpcklpd       %xmm4, %xmm3, %xmm8     /* rho0, rho1 */
        vunpckhpd       %xmm4, %xmm3, %xmm9     /* u0,   u1   */
        vunpcklpd       %xmm6, %xmm5, %xmm10    /* rho2, rho3 */
        vunpckhpd       %xmm6, %xmm5, %xmm11    /* u2,   u3   */
        vinsertf128     $1, %xmm10, %ymm8, %ymm8        /* rho x4 */
        vinsertf128     $1, %xmm11, %ymm9, %ymm9        /* u   x4 */

        /* ---- load [p,gamma] pairs of the same 4 cells ---- */
        vmovupd         32(%rsi),  %xmm3        /* p0, g0 */
        vmovupd         88(%rsi),  %xmm4        /* p1, g1 */
        vmovupd         144(%rsi), %xmm5        /* p2, g2 */
        vmovupd         200(%rsi), %xmm6        /* p3, g3 */
        vunpcklpd       %xmm4, %xmm3, %xmm10    /* p0, p1 */
        vunpckhpd       %xmm4, %xmm3, %xmm12    /* g0, g1 */
        vunpcklpd       %xmm6, %xmm5, %xmm11    /* p2, p3 */
        vunpckhpd       %xmm6, %xmm5, %xmm13    /* g2, g3 */
        vinsertf128     $1, %xmm11, %ymm10, %ymm10      /* p x4 */
        vinsertf128     $1, %xmm13, %ymm12, %ymm12      /* g x4 */

        vmulpd          %ymm10, %ymm12, %ymm10  /* g*p */
        vdivpd          %ymm8,  %ymm10, %ymm10  /* g*p/rho */
        vsqrtpd         %ymm10, %ymm10          /* sound speed */
        vandpd          %ymm7,  %ymm9,  %ymm9   /* |u| */
        vaddpd          %ymm10, %ymm9,  %ymm9   /* |u| + c */
        vmaxpd          %ymm9,  %ymm2,  %ymm2

        add             $224, %rsi              /* 4 cells * 56 bytes */
        sub             $4, %rcx
        jae             .Lloop4

.Ltail:
        add             $4, %rcx                /* remaining cells: 0..3 */

        /* horizontal max of ymm2 -> xmm2 low lane */
        vextractf128    $1, %ymm2, %xmm3
        vmaxpd          %xmm3, %xmm2, %xmm2
        vunpckhpd       %xmm2, %xmm2, %xmm3
        vmaxsd          %xmm3, %xmm2, %xmm2

        test            %rcx, %rcx
        jz              .Ldone

        .p2align 4
.Ltailloop:
        vmovsd          32(%rsi), %xmm3         /* p */
        vmulsd          40(%rsi), %xmm3, %xmm3  /* p*gamma */
        vdivsd          0(%rsi),  %xmm3, %xmm3  /* /rho */
        vsqrtsd         %xmm3, %xmm3, %xmm3
        vmovsd          8(%rsi), %xmm4          /* u */
        vandpd          %xmm7, %xmm4, %xmm4     /* |u| */
        vaddsd          %xmm3, %xmm4, %xmm4
        vmaxsd          %xmm4, %xmm2, %xmm2
        add             $56, %rsi
        dec             %rcx
        jnz             .Ltailloop

.Ldone:
        vmovsd          .LCone(%rip), %xmm5
        vdivsd          %xmm0, %xmm5, %xmm5     /* 1/dx */
        vmulsd          %xmm5, %xmm2, %xmm2     /* maxrate */

        vxorpd          %xmm3, %xmm3, %xmm3
        vucomisd        %xmm3, %xmm2
        jp              .Lcompute               /* NaN -> not equal to zero */
        je              .Lhuge

.Lcompute:
        vdivsd          %xmm2, %xmm1, %xmm0     /* cfl / maxrate */
        vzeroupper
        ret

.Lhuge:
        vmovsd          .LCdblmax(%rip), %xmm0
        vzeroupper
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section        .rodata.cst8,"aM",@progbits,8
        .p2align 3
.LCone:
        .quad   0x3ff0000000000000              /* 1.0 */
.LCdblmax:
        .quad   0x7fefffffffffffff              /* DBL_MAX */

        .section        .note.GNU-stack,"",@progbits
