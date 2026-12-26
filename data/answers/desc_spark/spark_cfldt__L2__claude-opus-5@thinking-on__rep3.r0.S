/* spark_cfldt: CFL timestep from primitive state (7 doubles per cell)
 *
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *   n   -> %rdi
 *   q   -> %rsi
 *   dx  -> %xmm0
 *   cfl -> %xmm1
 *
 * layout per cell i: q[7*i+0]=rho, +1=u, +2=v, +3=w, +4=p, +5=gamma, +6=eint
 *
 * a2 = gamma*p/rho ; s = |u| + sqrt(a2) ; R = s*(1/dx)
 * R* = 0; for i in order: if cfl*R_i > cfl*R* then R* = R_i
 * return (R* != 0) ? cfl/R* : DBL_MAX
 *
 * The per-cell arithmetic is done 4 cells at a time with AVX (element-wise
 * identical to the scalar operations), while the max-selection is performed
 * strictly in cell order so the exact (order dependent) semantics above hold.
 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt,@function
    .align  16
spark_cfldt:
    /* lambda = 1.0 / dx */
    vmovsd       .LCone(%rip), %xmm2
    vdivsd       %xmm0, %xmm2, %xmm2          /* xmm2 = 1/dx            */
    vbroadcastsd %xmm2, %ymm3                 /* ymm3 = lambda x4       */
    vbroadcastsd %xmm1, %ymm4                 /* ymm4 = cfl    x4       */
    vbroadcastsd .LCabs(%rip), %ymm5          /* ymm5 = abs mask x4     */

    vxorpd  %xmm6, %xmm6, %xmm6               /* Rstar = 0              */
    vxorpd  %xmm7, %xmm7, %xmm7               /* sbest = cfl*Rstar = 0  */

    subq    $4, %rdi
    jb      .Ltail

    .align  16
.Lblock:
    /* ---- gather rho (offsets 0,56,112,168) ---- */
    vmovsd      0(%rsi), %xmm8
    vmovhpd     56(%rsi), %xmm8, %xmm8
    vmovsd      112(%rsi), %xmm9
    vmovhpd     168(%rsi), %xmm9, %xmm9
    vinsertf128 $1, %xmm9, %ymm8, %ymm8       /* rho   */

    /* ---- gather u (offsets 8,64,120,176) ---- */
    vmovsd      8(%rsi), %xmm10
    vmovhpd     64(%rsi), %xmm10, %xmm10
    vmovsd      120(%rsi), %xmm11
    vmovhpd     176(%rsi), %xmm11, %xmm11
    vinsertf128 $1, %xmm11, %ymm10, %ymm10    /* u     */

    /* ---- gather p (offsets 32,88,144,200) ---- */
    vmovsd      32(%rsi), %xmm12
    vmovhpd     88(%rsi), %xmm12, %xmm12
    vmovsd      144(%rsi), %xmm13
    vmovhpd     200(%rsi), %xmm13, %xmm13
    vinsertf128 $1, %xmm13, %ymm12, %ymm12    /* p     */

    /* ---- gather gamma (offsets 40,96,152,208) ---- */
    vmovsd      40(%rsi), %xmm14
    vmovhpd     96(%rsi), %xmm14, %xmm14
    vmovsd      152(%rsi), %xmm15
    vmovhpd     208(%rsi), %xmm15, %xmm15
    vinsertf128 $1, %xmm15, %ymm14, %ymm14    /* gamma */

    vmulpd  %ymm12, %ymm14, %ymm12            /* gamma*p            */
    vdivpd  %ymm8,  %ymm12, %ymm12            /* a2 = gamma*p/rho   */
    vsqrtpd %ymm12, %ymm12                    /* a = sqrt(a2)       */
    vandpd  %ymm5,  %ymm10, %ymm10            /* |u|                */
    vaddpd  %ymm12, %ymm10, %ymm10            /* s = |u| + a        */
    vmulpd  %ymm3,  %ymm10, %ymm10            /* R = s*lambda       */
    vmulpd  %ymm4,  %ymm10, %ymm11            /* t = cfl*R          */

    vmovupd %ymm10, -64(%rsp)                 /* R[0..3] (red zone) */
    vmovupd %ymm11, -32(%rsp)                 /* t[0..3]            */

    /* ---- sequential selection, cell order preserved ---- */
    vmovsd   -32(%rsp), %xmm0
    vcomisd  %xmm7, %xmm0
    jbe      .Lb1
    vmovapd  %xmm0, %xmm7
    vmovsd   -64(%rsp), %xmm6
.Lb1:
    vmovsd   -24(%rsp), %xmm0
    vcomisd  %xmm7, %xmm0
    jbe      .Lb2
    vmovapd  %xmm0, %xmm7
    vmovsd   -56(%rsp), %xmm6
.Lb2:
    vmovsd   -16(%rsp), %xmm0
    vcomisd  %xmm7, %xmm0
    jbe      .Lb3
    vmovapd  %xmm0, %xmm7
    vmovsd   -48(%rsp), %xmm6
.Lb3:
    vmovsd   -8(%rsp), %xmm0
    vcomisd  %xmm7, %xmm0
    jbe      .Lb4
    vmovapd  %xmm0, %xmm7
    vmovsd   -40(%rsp), %xmm6
.Lb4:
    addq    $224, %rsi                        /* 4 cells * 56 bytes */
    subq    $4, %rdi
    jae     .Lblock

.Ltail:
    addq    $4, %rdi
    jz      .Ldone

    .align  16
.Lscalar:
    vmovsd  40(%rsi), %xmm0                   /* gamma              */
    vmulsd  32(%rsi), %xmm0, %xmm0            /* gamma*p            */
    vdivsd  0(%rsi), %xmm0, %xmm0             /* a2                 */
    vsqrtsd %xmm0, %xmm0, %xmm0               /* a                  */
    vmovsd  8(%rsi), %xmm2                    /* u                  */
    vandpd  %xmm5, %xmm2, %xmm2               /* |u|                */
    vaddsd  %xmm0, %xmm2, %xmm0               /* s                  */
    vmulsd  %xmm3, %xmm0, %xmm0               /* R                  */
    vmulsd  %xmm4, %xmm0, %xmm1               /* t = cfl*R          */
    vcomisd %xmm7, %xmm1
    jbe     .Lsnext
    vmovapd %xmm1, %xmm7
    vmovapd %xmm0, %xmm6
.Lsnext:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lscalar

.Ldone:
    vxorpd   %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm6                     /* Rstar == 0 ?       */
    je       .Lmax
    vdivsd   %xmm6, %xmm4, %xmm0              /* cfl / Rstar        */
    vzeroupper
    ret
.Lmax:
    vmovsd   .LCdmax(%rip), %xmm0             /* DBL_MAX            */
    vzeroupper
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  8
.LCone:
    .quad   0x3ff0000000000000                /* 1.0                */
.LCabs:
    .quad   0x7fffffffffffffff                /* |x| mask           */
.LCdmax:
    .quad   0x7fefffffffffffff                /* DBL_MAX            */

    .section .note.GNU-stack,"",@progbits
