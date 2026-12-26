/* spark_cfldt: CFL timestep from primitive state array
 *
 *   double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   n   -> %rdi
 *   q   -> %rsi
 *   dx  -> %xmm0
 *   cfl -> %xmm1
 *   result -> %xmm0
 *
 * q layout: 7 doubles per cell: rho, u, v, w, p, gamma, eint
 *   a2 = gamma*p/rho ; s = |u| + sqrt(a2) ; R = s * (1/dx)
 *   R* = max(0, max_i R_i) ; return (R* != 0) ? cfl/R* : DBL_MAX
 *
 * x86-64 System V, SSE2/AVX/AVX2 only (no AVX-512).
 */

    .section .rodata
    .align 8
.LC_one:
    .quad   0x3ff0000000000000          /* 1.0                     */
.LC_abs:
    .quad   0x7fffffffffffffff          /* mask clearing sign bit  */
.LC_dmax:
    .quad   0x7fefffffffffffff          /* DBL_MAX                 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    .cfi_startproc

    /* lambda = 1.0 / dx  (rounded once, then used as a multiplier) */
    vmovsd       .LC_one(%rip), %xmm2
    vdivsd       %xmm0, %xmm2, %xmm2            /* xmm2 = 1/dx           */
    vmovapd      %xmm1, %xmm14                  /* xmm14 = cfl           */
    vbroadcastsd %xmm2, %ymm15                  /* ymm15 = lambda x4     */
    vbroadcastsd .LC_abs(%rip), %ymm13          /* ymm13 = abs mask      */
    vxorpd       %xmm12, %xmm12, %xmm12         /* ymm12 = R* = 0        */

    movq         %rdi, %rax                     /* remaining cells       */
    subq         $4, %rax
    jb           .Lreduce                       /* fewer than 4 cells    */

    /* ---------------- 4 cells per iteration (224 bytes) -------------- */
    .align 16
.Lvec:
    /* pairs [rho,u] of the four cells */
    vmovupd      (%rsi), %xmm0
    vinsertf128  $1, 56(%rsi), %ymm0, %ymm0     /* rho0,u0,rho1,u1       */
    vmovupd      112(%rsi), %xmm1
    vinsertf128  $1, 168(%rsi), %ymm1, %ymm1    /* rho2,u2,rho3,u3       */
    /* pairs [p,gamma] of the four cells */
    vmovupd      32(%rsi), %xmm2
    vinsertf128  $1, 88(%rsi), %ymm2, %ymm2     /* p0,g0,p1,g1           */
    vmovupd      144(%rsi), %xmm3
    vinsertf128  $1, 200(%rsi), %ymm3, %ymm3    /* p2,g2,p3,g3           */

    /* transpose (lane order 0,2,1,3 -- irrelevant for a maximum) */
    vunpcklpd    %ymm1, %ymm0, %ymm4            /* rho                   */
    vunpckhpd    %ymm1, %ymm0, %ymm5            /* u                     */
    vunpcklpd    %ymm3, %ymm2, %ymm6            /* p                     */
    vunpckhpd    %ymm3, %ymm2, %ymm7            /* gamma                 */

    vmulpd       %ymm7, %ymm6, %ymm6            /* gamma*p               */
    vdivpd       %ymm4, %ymm6, %ymm6            /* a2 = gamma*p/rho      */
    vsqrtpd      %ymm6, %ymm6                   /* a                     */
    vandpd       %ymm13, %ymm5, %ymm5           /* |u|                   */
    vaddpd       %ymm5, %ymm6, %ymm6            /* s = |u| + a           */
    vmulpd       %ymm15, %ymm6, %ymm6           /* R = s*lambda          */

    vcmppd       $30, %ymm12, %ymm6, %ymm8      /* R > R*  (GT_OQ)       */
    vblendvpd    %ymm8, %ymm6, %ymm12, %ymm12   /* R* = max              */

    addq         $224, %rsi
    subq         $4, %rax
    jae          .Lvec

.Lreduce:
    addq         $4, %rax                       /* 0..3 cells left       */
    /* horizontal maximum of the four accumulator lanes (never NaN) */
    vextractf128 $1, %ymm12, %xmm0
    vmaxpd       %xmm0, %xmm12, %xmm12
    vunpckhpd    %xmm12, %xmm12, %xmm0
    vmaxsd       %xmm0, %xmm12, %xmm12

    testq        %rax, %rax
    jz           .Lfinal

    /* ------------------------- scalar tail -------------------------- */
    .align 16
.Ltail:
    vmovsd       32(%rsi), %xmm2                /* p                     */
    vmulsd       40(%rsi), %xmm2, %xmm2         /* gamma*p               */
    vdivsd       (%rsi), %xmm2, %xmm2           /* /rho                  */
    vsqrtsd      %xmm2, %xmm2, %xmm2            /* a                     */
    vmovsd       8(%rsi), %xmm1                 /* u                     */
    vandpd       %xmm13, %xmm1, %xmm1           /* |u|                   */
    vaddsd       %xmm1, %xmm2, %xmm2            /* s                     */
    vmulsd       %xmm15, %xmm2, %xmm2           /* R = s*lambda          */
    vcmpsd       $30, %xmm12, %xmm2, %xmm3      /* R > R*                */
    vblendvpd    %xmm3, %xmm2, %xmm12, %xmm12
    addq         $56, %rsi
    decq         %rax
    jnz          .Ltail

.Lfinal:
    vxorpd       %xmm0, %xmm0, %xmm0
    vucomisd     %xmm0, %xmm12
    je           .Lzero                         /* R* == 0 -> DBL_MAX    */
    vdivsd       %xmm12, %xmm14, %xmm0          /* cfl / R*              */
    vzeroupper
    ret

.Lzero:
    vmovsd       .LC_dmax(%rip), %xmm0
    vzeroupper
    ret

    .cfi_endproc
    .size   spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
