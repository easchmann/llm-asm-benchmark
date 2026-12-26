    .text
    .globl spark_shockdetect
    .type   spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi  = n        number of real cells
 *   rsi  = q        primitives, 7 doubles/cell, cells -1 .. n
 *   xmm0 = tiny     tau
 *   rdx  = shock    output array of n longs
 *
 * Cell j starts at byte offset 56*(j+1) from q:
 *   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e
 *
 *   c_j     = sqrt(gamma_j * p_j / max(rho_j, tau))
 *   p_min   = min(p_{i-1}, p_i, p_{i+1})
 *   c_min   = min(c_{i-1}, c_i, c_{i+1})
 *   D_i     = 0.5*(u_{i+1} - u_{i-1})
 *   G_i     = |0.5*(p_{i+1} - p_{i-1})|
 *   shock_i = (G_i >= 0.5*p_min) && (D_i <= -0.1*c_min)
 *
 * A three-cell sliding window of (p, c, u) is kept in registers, so every
 * cell's divide and square root is evaluated exactly once overall.
 *
 * Loop register map:
 *   xmm4 = p_{i-1}  xmm5 = c_{i-1}  xmm10 = u_{i-1}
 *   xmm6 = p_i      xmm7 = c_i      xmm11 = u_i
 *   xmm2 = p_{i+1}  xmm3 = c_{i+1}  xmm1  = u_{i+1}
 *   xmm15 = tau     xmm13 = 0.5     xmm14 = -0.1    xmm12 = abs mask
 */
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        movapd  %xmm0,  %xmm15                  /* tau = tiny              */
        movsd   .Lhalf(%rip),    %xmm13         /* 0.5                     */
        movsd   .Lmtenth(%rip),  %xmm14         /* -0.1                    */
        movapd  .Labsmask(%rip), %xmm12         /* clears the sign bit     */

/* ---------- prime the window with cell -1 (offset 0) ---------- */
        movsd   0(%rsi),  %xmm1                 /* rho_{-1}                */
        maxsd   %xmm15,   %xmm1                 /* max(rho, tau)           */
        movsd   32(%rsi), %xmm4                 /* p_{-1}                  */
        movsd   40(%rsi), %xmm5                 /* gamma_{-1}              */
        mulsd   %xmm4,    %xmm5                 /* gamma*p                 */
        divsd   %xmm1,    %xmm5                 /* / max(rho,tau)          */
        sqrtsd  %xmm5,    %xmm5                 /* c_{-1}                  */
        movsd   8(%rsi),  %xmm10                /* u_{-1}                  */

/* ---------- prime the window with cell 0 (offset 56) ---------- */
        movsd   56(%rsi), %xmm1                 /* rho_0                   */
        maxsd   %xmm15,   %xmm1
        movsd   88(%rsi), %xmm6                 /* p_0                     */
        movsd   96(%rsi), %xmm7                 /* gamma_0                 */
        mulsd   %xmm6,    %xmm7
        divsd   %xmm1,    %xmm7
        sqrtsd  %xmm7,    %xmm7                 /* c_0                     */
        movsd   64(%rsi), %xmm11                /* u_0                     */

        leaq    112(%rsi), %rcx                 /* -> cell 1, the i+1 cell */
        xorl    %eax, %eax                      /* i = 0                   */

/* ------------------------------ main loop ------------------------------ */
.Lloop:
        /* ----- cell i+1: sound speed, pressure, velocity ----- */
        movsd   0(%rcx),  %xmm1                 /* rho_{i+1}               */
        maxsd   %xmm15,   %xmm1                 /* max(rho, tau)           */
        movsd   32(%rcx), %xmm2                 /* p_{i+1}                 */
        movsd   40(%rcx), %xmm3                 /* gamma_{i+1}             */
        mulsd   %xmm2,    %xmm3
        divsd   %xmm1,    %xmm3
        sqrtsd  %xmm3,    %xmm3                 /* c_{i+1}                 */
        movsd   8(%rcx),  %xmm1                 /* u_{i+1}                 */

        /* ----- G_i = |0.5*(p_{i+1} - p_{i-1})| ----- */
        movapd  %xmm2,  %xmm8
        subsd   %xmm4,  %xmm8
        mulsd   %xmm13, %xmm8
        andpd   %xmm12, %xmm8                   /* G_i                     */

        /* ----- D_i = 0.5*(u_{i+1} - u_{i-1}) ----- */
        movapd  %xmm1,  %xmm9
        subsd   %xmm10, %xmm9
        mulsd   %xmm13, %xmm9                   /* D_i                     */

        /* ----- 0.5 * p_min ----- */
        movapd  %xmm4,  %xmm0
        minsd   %xmm6,  %xmm0
        minsd   %xmm2,  %xmm0                   /* p_min                   */
        mulsd   %xmm13, %xmm0                   /* 0.5 * p_min             */

        /* ----- -0.1 * c_min ----- */
        minsd   %xmm7,  %xmm5                   /* reuse? no: keep c_{i-1} */
        /* (c_{i-1} is still needed only here, and it is overwritten by the
           window shift below, so consuming it in place is safe.)          */
        minsd   %xmm3,  %xmm5                   /* c_min                   */
        mulsd   %xmm14, %xmm5                   /* -0.1 * c_min            */

        /* ----- combine the two conditions ----- */
        xorl    %r8d, %r8d
        comisd  %xmm0, %xmm8                    /* G_i  vs  0.5*p_min      */
        jb      .Lstore                         /* G < thr (or NaN) -> 0   */
        comisd  %xmm9, %xmm5                    /* -0.1*c_min  vs  D_i     */
        jb      .Lstore                         /* thr < D (or NaN) -> 0   */
        movl    $1, %r8d

.Lstore:
        movq    %r8, (%rdx,%rax,8)

        /* ----- slide the window: (i-1,i) <- (i,i+1) ----- */
        movapd  %xmm6,  %xmm4                   /* p_{i-1} <- p_i          */
        movapd  %xmm7,  %xmm5                   /* c_{i-1} <- c_i          */
        movapd  %xmm11, %xmm10                  /* u_{i-1} <- u_i          */
        movapd  %xmm2,  %xmm6                   /* p_i     <- p_{i+1}      */
        movapd  %xmm3,  %xmm7                   /* c_i     <- c_{i+1}      */
        movapd  %xmm1,  %xmm11                  /* u_i     <- u_{i+1}      */

        addq    $56, %rcx                       /* next i+1 cell           */
        addq    $1,  %rax
        cmpq    %rdi, %rax
        jb      .Lloop

.Ldone:
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.Lhalf:
        .double 0.5
.Lmtenth:
        .double -0.1
        .section .note.GNU-stack,"",@progbits
