/* spark_cfldt: double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * SysV AMD64:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl, result in xmm0
 *
 * Layout: 7 doubles per cell: [rho, u, v, w, p, gamma, eint]
 *   rho   -> +0
 *   u     -> +8
 *   p     -> +32
 *   gamma -> +40
 *
 * maxs = max_i ( |u[i]| + sqrt(gamma[i]*p[i]/rho[i]) )
 * maxrate = maxs * (1/dx)          (multiplication by a positive constant is
 *                                   monotone, so this equals max_i rate_i)
 * return (maxrate != 0) ? cfl/maxrate : DBL_MAX
 */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
    .p2align 4
spark_cfldt:
    vmovapd %xmm1, %xmm14            /* cfl */
    vmovapd %xmm0, %xmm13            /* dx  */
    vxorpd  %xmm6, %xmm6, %xmm6      /* accumulator (max) = 0 */
    vbroadcastsd .LCabs(%rip), %ymm15 /* |.| mask */

    movq    %rdi, %rcx
    shrq    $2, %rcx                 /* number of 4-cell blocks */
    andq    $3, %rdi                 /* leftover cells */
    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lloop4:
    /* rho -> ymm0 */
    vmovsd      0(%rsi), %xmm0
    vmovhpd     56(%rsi), %xmm0, %xmm0
    vmovsd      112(%rsi), %xmm1
    vmovhpd     168(%rsi), %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm0, %ymm0

    /* u -> ymm2 */
    vmovsd      8(%rsi), %xmm2
    vmovhpd     64(%rsi), %xmm2, %xmm2
    vmovsd      120(%rsi), %xmm3
    vmovhpd     176(%rsi), %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm2

    /* p -> ymm4 */
    vmovsd      32(%rsi), %xmm4
    vmovhpd     88(%rsi), %xmm4, %xmm4
    vmovsd      144(%rsi), %xmm5
    vmovhpd     200(%rsi), %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4

    /* gamma -> ymm1 */
    vmovsd      40(%rsi), %xmm1
    vmovhpd     96(%rsi), %xmm1, %xmm1
    vmovsd      152(%rsi), %xmm3
    vmovhpd     208(%rsi), %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm1, %ymm1

    vmulpd  %ymm4, %ymm1, %ymm1      /* gamma*p        */
    vdivpd  %ymm0, %ymm1, %ymm1      /* /rho           */
    vsqrtpd %ymm1, %ymm1             /* sound speed    */
    vandpd  %ymm15, %ymm2, %ymm2     /* |u|            */
    vaddpd  %ymm2, %ymm1, %ymm1      /* sqrt + |u|     */
    vmaxpd  %ymm1, %ymm6, %ymm6

    addq    $224, %rsi
    decq    %rcx
    jne     .Lloop4

    /* horizontal max of ymm6 */
    vextractf128 $1, %ymm6, %xmm0
    vmaxpd  %xmm0, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm0
    vmaxsd  %xmm0, %xmm6, %xmm6

.Ltail:
    testq   %rdi, %rdi
    je      .Ldone

    .p2align 4
.Ltailloop:
    vmovsd  8(%rsi), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0     /* |u| */
    vmovsd  40(%rsi), %xmm1          /* gamma */
    vmulsd  32(%rsi), %xmm1, %xmm1   /* gamma*p */
    vdivsd  0(%rsi), %xmm1, %xmm1    /* /rho */
    vsqrtsd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmaxsd  %xmm0, %xmm6, %xmm6

    addq    $56, %rsi
    decq    %rdi
    jne     .Ltailloop

.Ldone:
    vmovsd  .LCone(%rip), %xmm0
    vdivsd  %xmm13, %xmm0, %xmm1     /* 1/dx */
    vmulsd  %xmm1, %xmm6, %xmm6      /* maxrate */
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm6
    je      .Lzero
    vdivsd  %xmm6, %xmm14, %xmm0     /* cfl / maxrate */
    vzeroupper
    ret

.Lzero:
    vmovsd  .LCdblmax(%rip), %xmm0
    vzeroupper
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.LCabs:
    .quad   0x7fffffffffffffff
.LCone:
    .quad   0x3ff0000000000000       /* 1.0 */
.LCdblmax:
    .quad   0x7fefffffffffffff       /* DBL_MAX */

    .section .note.GNU-stack,"",@progbits
