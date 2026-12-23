/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * A cell is 7 consecutive doubles:
 *     [ rho, ux, uy, uz, p, gamma, eint ]
 *
 * System V AMD64 ABI:
 *     n   -> rdi
 *     q   -> rsi
 *     dx  -> xmm0
 *     cfl -> xmm1
 *     result returned in xmm0
 *
 * Computed for each cell (u = x-velocity, p = pressure, gamma = adiabatic index):
 *     a2     = gamma * p / rho
 *     s      = |u| + sqrt(a2)
 *     lambda = 1/dx
 *     R_i    = s * lambda
 *     R*     = max over cells of R_i, starting from 0
 *              (updated when cfl R_i > cfl R*)
 *     result = cfl / R*   or DBL_MAX when R* == 0
 *
 * Cells are processed two at a time using 128-bit SSE2 vectors across the two
 * cells; a single leftover cell is handled with scalar SSE2 code.  No external
 * calls, no AVX-512.
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function

spark_cfldt:
        pxor    %xmm8, %xmm8                    /* R* = 0.0 (both lanes) */
        movapd  .Lsignmask(%rip), %xmm3         /* clears the sign bit  */
        shufpd  $0, %xmm1, %xmm1                /* {cfl, cfl}           */
        movsd   .Lone(%rip), %xmm2
        divsd   %xmm0, %xmm2                    /* lambda = 1/dx        */
        shufpd  $0, %xmm2, %xmm2                /* {lambda, lambda}     */

        cmpq    $2, %rdi
        jl      .Lreduce                        /* fewer than 2 cells   */

        /* ---- two cells per iteration ------------------------------- */
.Lpair:
        movupd  (%rsi), %xmm4                   /* [rho_i, u_i]         */
        movupd  32(%rsi), %xmm5                 /* [p_i, gamma_i]       */
        movupd  56(%rsi), %xmm6                 /* [rho_j, u_j]         */
        movupd  88(%rsi), %xmm7                 /* [p_j, gamma_j]       */

        movapd  %xmm4, %xmm10
        movapd  %xmm5, %xmm11

        shufpd  $3, %xmm6, %xmm4                /* [u_i, u_j]           */
        shufpd  $0, %xmm6, %xmm10               /* [rho_i, rho_j]       */
        shufpd  $3, %xmm7, %xmm5                /* [gamma_i, gamma_j]   */
        shufpd  $0, %xmm7, %xmm11               /* [p_i, p_j]           */

        mulpd   %xmm11, %xmm5                   /* gamma * p            */
        divpd   %xmm10, %xmm5                   /* a^2 = gamma*p/rho    */
        sqrtpd  %xmm5, %xmm5                    /* a = sqrt(a^2)        */
        andpd   %xmm3, %xmm4                    /* |u|                  */
        addpd   %xmm5, %xmm4                    /* s = |u| + a          */
        mulpd   %xmm2, %xmm4                    /* R_i = s * lambda     */

        movapd  %xmm4, %xmm10                   /* R_i                  */
        mulpd   %xmm1, %xmm4                    /* cfl R_i              */
        movapd  %xmm8, %xmm11
        mulpd   %xmm1, %xmm11                   /* cfl R*               */

        movapd  %xmm4, %xmm12
        cmppd   $0x1E, %xmm11, %xmm12           /* mask = cfl R_i > cfl R* */
        movapd  %xmm12, %xmm13
        andpd   %xmm10, %xmm12                  /* mask  & R_i          */
        andnpd  %xmm8, %xmm13                   /* ~mask & R*           */
        orpd    %xmm13, %xmm12                  /* selected R*          */
        movapd  %xmm12, %xmm8

        addq    $112, %rsi                      /* 2 cells * 56 bytes   */
        subq    $2, %rdi
        cmpq    $2, %rdi
        jge     .Lpair

        /* ---- fold the two lanes of R* into lane 0 ------------------ */
.Lreduce:
        movhlps %xmm8, %xmm9                    /* xmm9[0] = R*[1]      */
        comisd  %xmm9, %xmm8                    /* R*[0] ? R*[1]        */
        ja      .Ltailcheck                     /* keep lane 0          */
        movsd   %xmm9, %xmm8                    /* else take lane 1     */

        /* ---- optional single leftover cell ------------------------- */
.Ltailcheck:
        testq   %rdi, %rdi
        jz      .Ldone

        movsd   (%rsi),   %xmm4                 /* rho                  */
        movsd   8(%rsi),  %xmm5                 /* u                    */
        movsd   32(%rsi), %xmm6                 /* p                    */
        movsd   40(%rsi), %xmm7                 /* gamma                */

        mulsd   %xmm6, %xmm7                    /* gamma * p            */
        divsd   %xmm4, %xmm7                    /* a^2 = gamma*p/rho    */
        sqrtsd  %xmm7, %xmm7                    /* a = sqrt(a^2)        */
        andpd   %xmm3, %xmm5                    /* |u|                  */
        addsd   %xmm7, %xmm5                    /* s = |u| + a          */
        mulsd   %xmm2, %xmm5                    /* R_i = s * lambda     */

        movapd  %xmm5, %xmm10                   /* R_i                  */
        mulsd   %xmm1, %xmm5                    /* cfl R_i              */
        movapd  %xmm8, %xmm11
        mulsd   %xmm1, %xmm11                   /* cfl R*               */
        comisd  %xmm11, %xmm5                   /* cfl R_i ? cfl R*     */
        jbe     .Ldone                          /* not strictly greater */
        movsd   %xmm10, %xmm8                   /* R* <- R_i            */

        /* ---- result ------------------------------------------------ */
.Ldone:
        pxor    %xmm14, %xmm14
        ucomisd %xmm14, %xmm8                   /* R* ? 0.0             */
        je      .Lemit_dbmax
        movapd  %xmm1, %xmm0                    /* cfl                  */
        divsd   %xmm8, %xmm0                    /* cfl / R*             */
        ret

.Lemit_dbmax:
        movsd   .Ldbmax(%rip), %xmm0            /* DBL_MAX              */
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .p2align 4
.Lsignmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lone:
        .quad   0x3ff0000000000000              /* 1.0 */
.Ldbmax:
        .quad   0x7fefffffffffffff              /* DBL_MAX */

        .section .note.GNU-stack,"",@progbits
