/*
 *  double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 *  SysV AMD64:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl, result in xmm0.
 *
 *  q[] holds n cells, 7 doubles each (no guard cells):
 *      [0] rho, [1] u, [2] v, [3] w, [4] p, [5] gamma, [6] eint
 *  cell i value v lives at q[7*i + v]; cell stride = 56 bytes.
 *
 *  rate(i) = ( |u| + sqrt(gamma*p/rho) ) * (1/dx)
 *  result  = cfl / max(rate)  if max(rate) != 0,  else DBL_MAX.
 *
 *  Only baseline SSE2 is used (works on every x86-64 CPU).
 *  Two cells are processed per iteration:
 *      load 16 bytes -> [rho_i , u_i ] and [rho_i+1 , u_i+1 ]
 *      load 16 bytes -> [p_i   , g_i ] and [p_i+1   , g_i+1 ]
 *      unpack        -> [rho_i , rho_i+1 ], [u_i , u_i+1 ],
 *                       [p_i   , p_i+1   ], [g_i , g_i+1   ]
 *  so every arithmetic operation is performed on two cells at once.
 *  A scalar path processes the last cell when n is odd.
 *  Results are bit-for-bit identical to the reference scalar formula.
 */

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        movq    %rdi, %rcx              /* remaining cells */

        /* invdx = 1.0 / dx , broadcast to both lanes */
        movsd   .LC_one(%rip), %xmm2
        divsd   %xmm0, %xmm2            /* xmm2 = 1/dx            */
        unpcklpd %xmm2, %xmm2           /* xmm2 = [invdx, invdx]  */

        xorpd   %xmm4, %xmm4            /* running max over pairs */
        xorpd   %xmm5, %xmm5            /* running max (odd tail) */

        cmpq    $2, %rcx
        jl      .Ltail                  /* n <= 1: no whole pair  */

        .p2align 4
.Lpair:
        movups  (%rsi), %xmm0           /* [rho_i  , u_i  ]       */
        movups  56(%rsi), %xmm3         /* [rho_i+1, u_i+1]       */
        movaps  %xmm0, %xmm6
        unpcklpd %xmm3, %xmm0           /* [rho_i  , rho_i+1]     */
        unpckhpd %xmm3, %xmm6           /* [u_i    , u_i+1  ]     */

        movups  32(%rsi), %xmm7         /* [p_i    , gamma_i  ]   */
        movups  88(%rsi), %xmm8         /* [p_i+1  , gamma_i+1]   */
        movaps  %xmm7, %xmm9
        unpcklpd %xmm8, %xmm7           /* [p_i    , p_i+1    ]   */
        unpckhpd %xmm8, %xmm9           /* [gamma_i, gamma_i+1]   */

        mulpd   %xmm7, %xmm9            /* gamma * p              */
        divpd   %xmm0, %xmm9            /* (gamma * p) / rho      */
        sqrtpd  %xmm9, %xmm9            /* sound speed            */
        andpd   .LC_abs(%rip), %xmm6    /* |u|                    */
        addpd   %xmm9, %xmm6            /* |u| + c                */
        mulpd   %xmm2, %xmm6            /* rate = (...) * (1/dx)  */
        maxpd   %xmm6, %xmm4            /* track maximum          */

        addq    $112, %rsi              /* 2 cells = 14 doubles   */
        subq    $2, %rcx
        cmpq    $2, %rcx
        jge     .Lpair

.Ltail:
        testq   %rcx, %rcx
        jz      .Lreduce                /* even n: nothing left   */

        /* one leftover cell, scalar */
        movsd   (%rsi), %xmm0           /* rho                    */
        movsd   8(%rsi), %xmm6          /* u                      */
        movsd   32(%rsi), %xmm7         /* p                      */
        movsd   40(%rsi), %xmm9         /* gamma                  */
        mulsd   %xmm7, %xmm9            /* gamma * p              */
        divsd   %xmm0, %xmm9            /* (gamma * p) / rho      */
        sqrtsd  %xmm9, %xmm9            /* sound speed            */
        andpd   .LC_abs(%rip), %xmm6    /* |u|                    */
        addsd   %xmm9, %xmm6            /* |u| + c                */
        mulsd   %xmm2, %xmm6            /* * (1/dx)               */
        movsd   %xmm6, %xmm5            /* rate of the last cell  */

.Lreduce:
        /* horizontal maximum: xmm5 = max(tail, pair lane 1, pair lane 0) */
        movhlps %xmm4, %xmm6            /* xmm6.lo = pair lane 1  */
        maxsd   %xmm6, %xmm5
        maxsd   %xmm4, %xmm5            /* xmm5.lo = maxrate      */

        pxor    %xmm6, %xmm6
        ucomisd %xmm6, %xmm5            /* maxrate == 0 ?         */
        je      .Lzero

        divsd   %xmm5, %xmm1            /* cfl / maxrate          */
        movsd   %xmm1, %xmm0
        ret

.Lzero:
        movsd   .LC_dblmax(%rip), %xmm0 /* DBL_MAX                */
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .align 16
.LC_abs:
        .quad   0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF
.LC_one:
        .quad   0x3FF0000000000000      /* 1.0                    */
.LC_dblmax:
        .quad   0x7FEFFFFFFFFFFFFF      /* DBL_MAX                */

        .section .note.GNU-stack,"",@progbits
