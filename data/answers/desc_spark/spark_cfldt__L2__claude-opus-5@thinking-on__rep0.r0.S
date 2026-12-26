/* spark_cfldt: CFL timestep from primitive state
 *
 *   double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * q layout: 7 doubles per cell: rho, u, v, w, p, gamma, eint
 *           offsets:             0   8  16  24  32    40    48
 * cell stride = 56 bytes.
 *
 * lambda = 1/dx ; a2 = gamma*p/rho ; s = |u| + sqrt(a2) ; R = s*lambda
 * R* = max(0, max_i R_i) ; result = (R* != 0) ? cfl/R* : DBL_MAX
 *
 * SSE2/AVX/AVX2 only (no AVX-512).  Calls no other function.
 */

    .section .rodata
    .align 32
.LC_abs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LC_one:
    .quad   0x3ff0000000000000          /* 1.0 */
.LC_dblmax:
    .quad   0x7fefffffffffffff          /* DBL_MAX */

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    /* lambda = 1.0 / dx */
    vmovsd          .LC_one(%rip), %xmm2
    vdivsd          %xmm0, %xmm2, %xmm2         /* xmm2 = 1/dx            */
    vmovapd         %xmm1, %xmm15               /* xmm15 = cfl            */
    vbroadcastsd    %xmm2, %ymm14               /* ymm14 = lambda x4      */
    vmovapd         .LC_abs(%rip), %ymm13       /* abs-value mask         */
    vxorpd          %xmm1, %xmm1, %xmm1         /* ymm1 = accumulator = 0 */

    movq            %rdi, %rcx
    shrq            $2, %rcx                    /* number of 4-cell blocks */
    andq            $3, %rdi                    /* remaining cells         */
    testq           %rcx, %rcx
    je              .Lreduce

    .align 16
.Lloop4:
    /* ---- load 4 cells ---- */
    vmovupd         0(%rsi), %xmm4
    vinsertf128     $1, 56(%rsi), %ymm4, %ymm4      /* [rho0,u0 | rho1,u1] */
    vmovupd         112(%rsi), %xmm5
    vinsertf128     $1, 168(%rsi), %ymm5, %ymm5     /* [rho2,u2 | rho3,u3] */
    vmovupd         32(%rsi), %xmm6
    vinsertf128     $1, 88(%rsi), %ymm6, %ymm6      /* [p0,g0 | p1,g1]     */
    vmovupd         144(%rsi), %xmm7
    vinsertf128     $1, 200(%rsi), %ymm7, %ymm7     /* [p2,g2 | p3,g3]     */

    vunpcklpd       %ymm5, %ymm4, %ymm8             /* rho   (permuted)    */
    vunpckhpd       %ymm5, %ymm4, %ymm9             /* u     (same perm)   */
    vunpcklpd       %ymm7, %ymm6, %ymm10            /* p                   */
    vunpckhpd       %ymm7, %ymm6, %ymm11            /* gamma               */

    vmulpd          %ymm10, %ymm11, %ymm12          /* gamma*p             */
    vdivpd          %ymm8, %ymm12, %ymm12           /* a2 = gamma*p/rho    */
    vandpd          %ymm13, %ymm9, %ymm9            /* |u|                 */
    vsqrtpd         %ymm12, %ymm12                  /* a = sqrt(a2)        */
    vaddpd          %ymm9, %ymm12, %ymm12           /* s = |u| + a         */
    vmulpd          %ymm14, %ymm12, %ymm12          /* R = s*lambda        */

    /* acc = (R > acc) ? R : acc   (NaN keeps acc) */
    vmaxpd          %ymm1, %ymm12, %ymm1

    addq            $224, %rsi
    decq            %rcx
    jne             .Lloop4

.Lreduce:
    /* horizontal max of ymm1 into xmm1 (low lane) */
    vextractf128    $1, %ymm1, %xmm2
    vmaxpd          %xmm2, %xmm1, %xmm1
    vunpckhpd       %xmm1, %xmm1, %xmm2
    vmaxsd          %xmm2, %xmm1, %xmm1

    testq           %rdi, %rdi
    je              .Lfinish

    .align 16
.Lloop1:
    vmovsd          32(%rsi), %xmm4                 /* p                   */
    vmulsd          40(%rsi), %xmm4, %xmm4          /* gamma*p             */
    vdivsd          0(%rsi), %xmm4, %xmm4           /* a2                  */
    vmovsd          8(%rsi), %xmm5                  /* u                   */
    vandpd          %xmm13, %xmm5, %xmm5            /* |u|                 */
    vsqrtsd         %xmm4, %xmm4, %xmm4             /* a                   */
    vaddsd          %xmm5, %xmm4, %xmm4             /* s                   */
    vmulsd          %xmm14, %xmm4, %xmm4            /* R                   */
    vmaxsd          %xmm1, %xmm4, %xmm1             /* acc                 */

    addq            $56, %rsi
    decq            %rdi
    jne             .Lloop1

.Lfinish:
    vxorpd          %xmm2, %xmm2, %xmm2
    vucomisd        %xmm2, %xmm1
    je              .Lzero
    vdivsd          %xmm1, %xmm15, %xmm0            /* cfl / R*            */
    vzeroupper
    ret

.Lzero:
    vmovsd          .LC_dblmax(%rip), %xmm0
    vzeroupper
    ret

    .size   spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
