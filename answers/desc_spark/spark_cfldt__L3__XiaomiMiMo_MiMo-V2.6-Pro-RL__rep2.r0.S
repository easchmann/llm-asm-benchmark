/*
 * spark_cfldt -- largest stable CFL timestep for a primitive state array.
 *
 *   double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * q holds n cells, 7 doubles per cell, no guard cells:
 *   q[7*i + 0] = density
 *   q[7*i + 1] = x-velocity
 *   q[7*i + 2] = y-velocity
 *   q[7*i + 3] = z-velocity
 *   q[7*i + 4] = pressure
 *   q[7*i + 5] = gamma
 *   q[7*i + 6] = internal energy per unit volume
 *
 *   rate_i   = (|vx_i| + sqrt(gamma_i * p_i / rho_i)) * (1/dx)
 *   result   = (max_i rate_i == 0) ? DBL_MAX : cfl / max_i rate_i
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.  SSE2/AVX/AVX2 only.
 */

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function

spark_cfldt:
    /* Arguments:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl.
       Nothing on the stack is used; all state lives in registers.        */

    /* ---- invdx = 1.0 / dx, replicated into all four lanes of ymm2 ---- */
    vmovsd     .LC_one(%rip), %xmm2
    vdivsd     %xmm0, %xmm2, %xmm2            /* xmm2 = 1.0/dx           */
    vunpcklpd  %xmm2, %xmm2, %xmm2            /* [invdx, invdx]          */
    vinsertf128 $1, %xmm2, %ymm2, %ymm2       /* broadcast to 4 lanes    */

    /* ---- |x| mask in ymm4, accumulators ------------------------------ */
    vbroadcastsd .LC_abs(%rip), %ymm4          /* 0x7fff...ffff per lane  */
    vpxor      %ymm3, %ymm3, %ymm3             /* vector max accumulator  */
    vpxor      %ymm15, %ymm15, %ymm15          /* scalar max accumulator  */

    /* ---- vector loop: 4 cells per iteration -------------------------- */
    mov        %rdi, %rcx
    shr        $2, %rcx                        /* number of 4-cell groups */
    test       %rcx, %rcx
    je         .Ltail

    .p2align 4
.Lvloop:
    /* [rho_i, vx_i] pairs of the four cells (16-byte loads) */
    vmovupd    (%rsi), %xmm0                    /* cell 0: rho0, vx0      */
    vmovupd    56(%rsi), %xmm5                  /* cell 1                 */
    vmovupd    112(%rsi), %xmm6                 /* cell 2                 */
    vmovupd    168(%rsi), %xmm7                 /* cell 3                 */

    vunpcklpd  %xmm5, %xmm0, %xmm8              /* [rho0, rho1]           */
    vunpckhpd  %xmm5, %xmm0, %xmm9              /* [vx0,  vx1 ]           */
    vunpcklpd  %xmm7, %xmm6, %xmm10             /* [rho2, rho3]           */
    vunpckhpd  %xmm7, %xmm6, %xmm11             /* [vx2,  vx3 ]           */
    vinsertf128 $1, %xmm10, %ymm8, %ymm8        /* rho0..rho3             */
    vinsertf128 $1, %xmm11, %ymm9, %ymm9        /* vx0..vx3               */

    /* [p_i, gamma_i] pairs of the four cells */
    vmovupd    32(%rsi), %xmm0                  /* p0, g0                 */
    vmovupd    88(%rsi), %xmm5                  /* p1, g1                 */
    vmovupd    144(%rsi), %xmm6                 /* p2, g2                 */
    vmovupd    200(%rsi), %xmm7                 /* p3, g3                 */

    vunpcklpd  %xmm5, %xmm0, %xmm10             /* [p0, p1]               */
    vunpckhpd  %xmm5, %xmm0, %xmm11             /* [g0, g1]               */
    vunpcklpd  %xmm7, %xmm6, %xmm12             /* [p2, p3]               */
    vunpckhpd  %xmm7, %xmm6, %xmm13             /* [g2, g3]               */
    vinsertf128 $1, %xmm12, %ymm10, %ymm10      /* p0..p3                 */
    vinsertf128 $1, %xmm13, %ymm11, %ymm11      /* g0..g3                 */

    /* cs = sqrt(gamma * p / rho) */
    vmulpd     %ymm10, %ymm11, %ymm11           /* gamma*p                */
    vdivpd     %ymm8, %ymm11, %ymm11            /* gamma*p / rho          */
    vsqrtpd    %ymm11, %ymm11                   /* sound speed            */

    /* rate = (|vx| + cs) * invdx ; accumulate the maximum */
    vandpd     %ymm4, %ymm9, %ymm9              /* |vx|                   */
    vaddpd     %ymm11, %ymm9, %ymm9
    vmulpd     %ymm2, %ymm9, %ymm9
    vmaxpd     %ymm9, %ymm3, %ymm3

    addq       $224, %rsi                       /* 4 cells * 56 bytes     */
    dec        %rcx
    jne        .Lvloop

    /* horizontal maximum over the four lanes of ymm3 -> xmm15 */
    vextractf128 $1, %ymm3, %xmm8               /* [m2, m3]               */
    vmaxpd     %xmm8, %xmm3, %xmm3              /* [max(m0,m2), max(m1,m3)] */
    vshufpd    $1, %xmm3, %xmm3, %xmm8          /* lanes swapped          */
    vmaxsd     %xmm8, %xmm3, %xmm15             /* max of the four rates  */

    /* ---- scalar tail: the remaining n % 4 cells ---------------------- */
.Ltail:
    and        $3, %rdi
    test       %rdi, %rdi
    je         .Lfinish

    .p2align 4
.Lsloop:
    vmovsd     (%rsi), %xmm8                    /* rho                    */
    vmovsd     8(%rsi), %xmm9                   /* x-velocity             */
    vmovsd     32(%rsi), %xmm10                 /* pressure               */
    vmovsd     40(%rsi), %xmm11                 /* gamma                  */

    vmulsd     %xmm10, %xmm11, %xmm11           /* gamma * p              */
    vdivsd     %xmm8, %xmm11, %xmm11            /* gamma * p / rho        */
    vsqrtsd    %xmm11, %xmm11, %xmm11           /* sound speed            */
    vandpd     %xmm4, %xmm9, %xmm9              /* |vx|                   */
    vaddsd     %xmm11, %xmm9, %xmm9             /* |vx| + cs              */
    vmulsd     %xmm2, %xmm9, %xmm9              /* * (1/dx)               */
    vmaxsd     %xmm9, %xmm15, %xmm15            /* running maximum        */

    addq       $56, %rsi
    dec        %rdi
    jne        .Lsloop

    /* ---- finish: cfl / max_rate, or DBL_MAX when max_rate == 0 ------- */
.Lfinish:
    vpxor      %xmm0, %xmm0, %xmm0
    vucomisd   %xmm0, %xmm15
    je         .Lzero                           /* max_rate == 0          */
    vdivsd     %xmm15, %xmm1, %xmm0             /* cfl / max_rate         */
    ret

.Lzero:
    vmovsd     .LC_dblmax(%rip), %xmm0          /* DBL_MAX                */
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.LC_one:
    .double 1.0
    .p2align 3
.LC_abs:
    .quad   0x7fffffffffffffff                  /* IEEE-754 |x| mask      */
    .p2align 3
.LC_dblmax:
    .quad   0x7fefffffffffffff                  /* DBL_MAX                */

    .section .note.GNU-stack,"",@progbits
