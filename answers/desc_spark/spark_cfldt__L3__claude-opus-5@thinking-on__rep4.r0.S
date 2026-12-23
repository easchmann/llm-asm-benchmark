    .section .rodata
    .align 32
.LCabs:
    .quad   0x7fffffffffffffff      /* mask to clear sign bit  */
.LCone:
    .double 1.0
.LCdblmax:
    .quad   0x7fefffffffffffff      /* DBL_MAX                 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    vxorpd          %xmm2, %xmm2, %xmm2        /* running max of (|vx|+cs) */
    vbroadcastsd    .LCabs(%rip), %ymm3        /* abs-value mask           */

    movq            %rdi, %rdx
    sarq            $2, %rdx                   /* number of 4-cell groups  */
    jz              .Lhmax

.Lvloop:
    /* ---- gather (rho, vx) for 4 cells ---- */
    vmovupd         (%rsi), %xmm4              /* [rho0, vx0] */
    vmovupd         56(%rsi), %xmm5            /* [rho1, vx1] */
    vmovupd         112(%rsi), %xmm6           /* [rho2, vx2] */
    vmovupd         168(%rsi), %xmm7           /* [rho3, vx3] */
    vunpcklpd       %xmm5, %xmm4, %xmm8        /* [rho0, rho1] */
    vunpckhpd       %xmm5, %xmm4, %xmm9        /* [vx0,  vx1 ] */
    vunpcklpd       %xmm7, %xmm6, %xmm10       /* [rho2, rho3] */
    vunpckhpd       %xmm7, %xmm6, %xmm11       /* [vx2,  vx3 ] */
    vinsertf128     $1, %xmm10, %ymm8, %ymm8   /* rho x4 */
    vinsertf128     $1, %xmm11, %ymm9, %ymm9   /* vx  x4 */

    /* ---- gather (p, gamma) for 4 cells ---- */
    vmovupd         32(%rsi), %xmm4            /* [p0, g0] */
    vmovupd         88(%rsi), %xmm5            /* [p1, g1] */
    vmovupd         144(%rsi), %xmm6           /* [p2, g2] */
    vmovupd         200(%rsi), %xmm7           /* [p3, g3] */
    vunpcklpd       %xmm5, %xmm4, %xmm10       /* [p0, p1] */
    vunpckhpd       %xmm5, %xmm4, %xmm11       /* [g0, g1] */
    vunpcklpd       %xmm7, %xmm6, %xmm12       /* [p2, p3] */
    vunpckhpd       %xmm7, %xmm6, %xmm13       /* [g2, g3] */
    vinsertf128     $1, %xmm12, %ymm10, %ymm10 /* p x4 */
    vinsertf128     $1, %xmm13, %ymm11, %ymm11 /* g x4 */

    /* ---- cs = sqrt(gamma*p/rho); rate = |vx| + cs ---- */
    vmulpd          %ymm10, %ymm11, %ymm10     /* gamma*p      */
    vdivpd          %ymm8, %ymm10, %ymm10      /* gamma*p/rho  */
    vsqrtpd         %ymm10, %ymm10             /* cs           */
    vandpd          %ymm3, %ymm9, %ymm9        /* |vx|         */
    vaddpd          %ymm9, %ymm10, %ymm10      /* |vx| + cs    */
    vmaxpd          %ymm10, %ymm2, %ymm2

    addq            $224, %rsi                 /* 4 cells * 56 bytes */
    decq            %rdx
    jnz             .Lvloop

.Lhmax:
    /* horizontal max of ymm2 into xmm2[0] */
    vextractf128    $1, %ymm2, %xmm4
    vmaxpd          %xmm4, %xmm2, %xmm2
    vunpckhpd       %xmm2, %xmm2, %xmm4
    vmaxsd          %xmm4, %xmm2, %xmm2

    andq            $3, %rdi                   /* leftover cells */
    jz              .Lfinish

.Ltloop:
    vmovsd          40(%rsi), %xmm4            /* gamma        */
    vmulsd          32(%rsi), %xmm4, %xmm4     /* gamma*p      */
    vdivsd          (%rsi), %xmm4, %xmm4       /* gamma*p/rho  */
    vsqrtsd         %xmm4, %xmm4, %xmm4        /* cs           */
    vmovsd          8(%rsi), %xmm5
    vandpd          %xmm3, %xmm5, %xmm5        /* |vx|         */
    vaddsd          %xmm5, %xmm4, %xmm4
    vmaxsd          %xmm4, %xmm2, %xmm2
    addq            $56, %rsi
    decq            %rdi
    jnz             .Ltloop

.Lfinish:
    vmovsd          .LCone(%rip), %xmm4
    vdivsd          %xmm0, %xmm4, %xmm4        /* 1/dx            */
    vmulsd          %xmm4, %xmm2, %xmm2        /* max rate        */
    vxorpd          %xmm5, %xmm5, %xmm5
    vucomisd        %xmm5, %xmm2
    je              .Lzero
    vdivsd          %xmm2, %xmm1, %xmm0        /* cfl / rate      */
    vzeroupper
    ret

.Lzero:
    vmovsd          .LCdblmax(%rip), %xmm0
    vzeroupper
    ret
    .size   spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
