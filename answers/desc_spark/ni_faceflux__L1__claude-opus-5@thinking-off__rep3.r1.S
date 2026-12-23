/* ni_faceflux - WENO5 + HLLC/HLL face fluxes, x86-64 SysV, GNU as
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *   flux on the stack
 *
 * One pass over cells c = -1 .. n: flattening coefficient, then the WENO5
 * left/right interface states (7 vars).  right[c-1] is carried in PREVR; once
 * left[c] is known, face c is emitted (faces 0 .. n).
 */

        .text

/* ---------------- scratch frame, %rbp relative ----------------
 * %rbp is established AFTER the callee-saved pushes, so everything
 * below %rbp is ours alone.  Nothing is pushed afterwards and no
 * calls are made, so %rsp stays put.
 */
        .set OFF_LEFT,   -64        /* left[c]    7 doubles */
        .set OFF_RIGHT, -128        /* right[c]   7 doubles */
        .set OFF_PREVR, -192        /* right[c-1] 7 doubles */
        .set OFF_FL,    -256        /* F_L 5 */
        .set OFF_FR,    -320        /* F_R 5 */
        .set OFF_UL,    -384        /* U_L 5 */
        .set OFF_UR,    -448        /* U_R 5 */
        .set OFF_F,     -512        /* F   5 */
        .set OFF_US,    -576        /* U*  5 */
        .set OFF_P1,    -640        /* R1,R2,R3 or L1,L2,L3 */
        .set OFF_BB,    -704        /* b1,b2,b3 */
        .set S_TINY,    -712
        .set S_SMALLD,  -720
        .set S_SMALLP,  -728
        .set S_CVISC,   -736
        .set S_FLUX,    -744
        .set S_N,       -752
        .set S_Q,       -760
        .set S_SHOCK,   -768
        .set S_HYBRID,  -776
        .set S_FLAT,    -784
        .set S_C,       -792
        .set S_RTMP,    -800
        .set S_SL,      -808
        .set S_SR,      -816
        .set S_QS,      -824
        .set S_PS,      -832
        .set S_S,       -840
        .set S_NK,      -848
        .set S_DK,      -856
        .set FRAMESZ,    896

        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $FRAMESZ, %rsp

        /* incoming stack: 56(%rbp) = flux
         *   return address at 56(%rbp)?  Layout after the 6 pushes:
         *     0(%rbp)  = saved rbp
         *     8(%rbp)  = saved r15
         *    16(%rbp)  = saved r14
         *    24(%rbp)  = saved r13
         *    32(%rbp)  = saved r12
         *    40(%rbp)  = saved rbx
         *    48(%rbp)  = return address
         *    56(%rbp)  = flux (first stack argument)
         */
        movq    %rdi, S_N(%rbp)
        movq    %rsi, S_Q(%rbp)
        movq    %rdx, S_SHOCK(%rbp)
        movq    %rcx, S_HYBRID(%rbp)
        movsd   %xmm0, S_TINY(%rbp)
        movsd   %xmm1, S_SMALLD(%rbp)
        movsd   %xmm2, S_SMALLP(%rbp)
        movsd   %xmm3, S_CVISC(%rbp)
        movq    56(%rbp), %rax
        movq    %rax, S_FLUX(%rbp)

        movq    $-1, %rbx                   /* c = -1 */

/* ===================== per-cell loop ===================== */
.Lcell:
        movq    %rbx, S_C(%rbp)

        /* %r12 = &q[7*(c+3)] = base of cell c */
        leaq    3(%rbx), %rax
        imulq   $56, %rax, %rax
        addq    S_Q(%rbp), %rax
        movq    %rax, %r12

        /* ---------------- step 1: flattening ---------------- */
        movsd   88(%r12), %xmm6             /* p[c+1] = 32 + 56 */
        subsd   -24(%r12), %xmm6            /* p[c-1] = 32 - 56 */
        andpd   .LCabs(%rip), %xmm6         /* d1 */
        movsd   144(%r12), %xmm1            /* p[c+2] = 32 + 112 */
        subsd   -80(%r12), %xmm1            /* p[c-2] = 32 - 112 */
        andpd   .LCabs(%rip), %xmm1         /* d2 */
        maxsd   .LCe99(%rip), %xmm1
        movapd  %xmm6, %xmm3
        divsd   %xmm1, %xmm3                /* b */
        movsd   40(%r12), %xmm4             /* gamma[c] */
        mulsd   32(%r12), %xmm4             /* gamma*p */
        movapd  %xmm6, %xmm5
        divsd   %xmm4, %xmm5                /* z */

        movsd   .LC085(%rip), %xmm0
        subsd   %xmm3, %xmm0
        divsd   .LC010(%rip), %xmm0
        minsd   .LC1(%rip), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0                /* a */

        movsd   .LC1(%rip), %xmm7           /* g = 1 */
        movsd   64(%r12), %xmm1             /* u[c+1] = 8 + 56 */
        comisd  8(%r12), %xmm1              /* u[c+1] vs u[c] */
        jae     .Lflatg
        movsd   .LC075(%rip), %xmm7
        subsd   %xmm5, %xmm7
        divsd   .LC050(%rip), %xmm7
        minsd   .LC1(%rip), %xmm7
        maxsd   %xmm0, %xmm7
.Lflatg:
        minsd   .LC1(%rip), %xmm7
        movsd   %xmm7, S_FLAT(%rbp)

        /* ------------- step 2: WENO5, k = 0..6 ------------- */
        xorl    %r13d, %r13d
.Lwk:
        movq    %r13, %rax
        shlq    $3, %rax
        leaq    (%r12,%rax), %r14           /* &q[cell c][k] */

        movsd   -112(%r14), %xmm8           /* s0 */
        movsd   -56(%r14), %xmm9            /* s1 */
        movsd   (%r14), %xmm10              /* s2 */
        movsd   56(%r14), %xmm11            /* s3 */
        movsd   112(%r14), %xmm12           /* s4 */

        /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
        movapd  %xmm9, %xmm0
        addsd   %xmm0, %xmm0
        movapd  %xmm8, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm10, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .LC1312(%rip), %xmm1
        movapd  %xmm9, %xmm0
        mulsd   .LC4(%rip), %xmm0
        movapd  %xmm8, %xmm2
        subsd   %xmm0, %xmm2
        movapd  %xmm10, %xmm0
        mulsd   .LC3(%rip), %xmm0
        addsd   %xmm0, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .LC025(%rip), %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, OFF_BB+0(%rbp)
        /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
        movapd  %xmm10, %xmm0
        addsd   %xmm0, %xmm0
        movapd  %xmm9, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm11, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .LC1312(%rip), %xmm1
        movapd  %xmm9, %xmm2
        subsd   %xmm11, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .LC025(%rip), %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, OFF_BB+8(%rbp)
        /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
        movapd  %xmm11, %xmm0
        addsd   %xmm0, %xmm0
        movapd  %xmm10, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm12, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .LC1312(%rip), %xmm1
        movapd  %xmm10, %xmm2
        mulsd   .LC3(%rip), %xmm2
        movapd  %xmm11, %xmm0
        mulsd   .LC4(%rip), %xmm0
        subsd   %xmm0, %xmm2
        addsd   %xmm12, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .LC025(%rip), %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, OFF_BB+16(%rbp)

        /* tau = |b1 - b3| */
        movsd   OFF_BB+0(%rbp), %xmm0
        subsd   %xmm1, %xmm0
        andpd   .LCabs(%rip), %xmm0
        /* ck = 1 + tau/(bk + 1e-36) */
        movsd   .LCe36(%rip), %xmm3
        movsd   OFF_BB+0(%rbp), %xmm1
        addsd   %xmm3, %xmm1
        movapd  %xmm0, %xmm13
        divsd   %xmm1, %xmm13
        addsd   .LC1(%rip), %xmm13          /* c1 */
        movsd   OFF_BB+8(%rbp), %xmm1
        addsd   %xmm3, %xmm1
        movapd  %xmm0, %xmm14
        divsd   %xmm1, %xmm14
        addsd   .LC1(%rip), %xmm14          /* c2 */
        movsd   OFF_BB+16(%rbp), %xmm1
        addsd   %xmm3, %xmm1
        movapd  %xmm0, %xmm15
        divsd   %xmm1, %xmm15
        addsd   .LC1(%rip), %xmm15          /* c3 */

        /* ---------- right-biased reconstruction ---------- */
        /* R1 = (2 s0 - 7 s1 + 11 s2)/6 */
        movapd  %xmm8, %xmm0
        addsd   %xmm0, %xmm0
        movapd  %xmm9, %xmm1
        mulsd   .LC7(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movapd  %xmm10, %xmm1
        mulsd   .LC11(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, OFF_P1+0(%rbp)
        /* R2 = (-s1 + 5 s2 + 2 s3)/6 */
        movapd  %xmm10, %xmm0
        mulsd   .LC5(%rip), %xmm0
        subsd   %xmm9, %xmm0
        movapd  %xmm11, %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, OFF_P1+8(%rbp)
        /* R3 = (2 s2 + 5 s3 - s4)/6 */
        movapd  %xmm10, %xmm0
        addsd   %xmm0, %xmm0
        movapd  %xmm11, %xmm1
        mulsd   .LC5(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   %xmm12, %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, OFF_P1+16(%rbp)

        movapd  %xmm13, %xmm0
        mulsd   .LC01(%rip), %xmm0
        movapd  %xmm14, %xmm1
        mulsd   .LC06(%rip), %xmm1
        movapd  %xmm15, %xmm2
        mulsd   .LC03(%rip), %xmm2
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3                /* sum of weights */
        mulsd   OFF_P1+0(%rbp), %xmm0
        mulsd   OFF_P1+8(%rbp), %xmm1
        mulsd   OFF_P1+16(%rbp), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, S_RTMP(%rbp)         /* r (pre-flattening) */

        /* ---------- left-biased reconstruction ---------- */
        /* L1 = (-s0 + 5 s1 + 2 s2)/6 */
        movapd  %xmm9, %xmm0
        mulsd   .LC5(%rip), %xmm0
        subsd   %xmm8, %xmm0
        movapd  %xmm10, %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, OFF_P1+0(%rbp)
        /* L2 = (2 s1 + 5 s2 - s3)/6 */
        movapd  %xmm9, %xmm0
        addsd   %xmm0, %xmm0
        movapd  %xmm10, %xmm1
        mulsd   .LC5(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   %xmm11, %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, OFF_P1+8(%rbp)
        /* L3 = (11 s2 - 7 s3 + 2 s4)/6 */
        movapd  %xmm10, %xmm0
        mulsd   .LC11(%rip), %xmm0
        movapd  %xmm11, %xmm1
        mulsd   .LC7(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movapd  %xmm12, %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, OFF_P1+16(%rbp)

        movapd  %xmm13, %xmm0
        mulsd   .LC03(%rip), %xmm0
        movapd  %xmm14, %xmm1
        mulsd   .LC06(%rip), %xmm1
        movapd  %xmm15, %xmm2
        mulsd   .LC01(%rip), %xmm2
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        mulsd   OFF_P1+0(%rbp), %xmm0
        mulsd   OFF_P1+8(%rbp), %xmm1
        mulsd   OFF_P1+16(%rbp), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        divsd   %xmm3, %xmm0                /* l (pre-flattening) */

        /* flattening blend */
        movsd   S_FLAT(%rbp), %xmm4
        movsd   .LC1(%rip), %xmm5
        subsd   %xmm4, %xmm5
        movapd  %xmm10, %xmm6
        mulsd   %xmm5, %xmm6                /* (1-flat)*s2 */
        mulsd   %xmm4, %xmm0
        addsd   %xmm6, %xmm0                /* l */
        movsd   S_RTMP(%rbp), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm6, %xmm1                /* r */

        /* if (r - s2)*(s2 - l) <= 0 then l = r = s2 */
        movapd  %xmm1, %xmm2
        subsd   %xmm10, %xmm2
        movapd  %xmm10, %xmm3
        subsd   %xmm0, %xmm3
        mulsd   %xmm3, %xmm2
        xorpd   %xmm4, %xmm4
        comisd  %xmm2, %xmm4                /* 0 vs prod */
        jb      .Lmono                      /* 0 < prod: keep */
        movapd  %xmm10, %xmm0
        movapd  %xmm10, %xmm1
.Lmono:
        movq    %r13, %rax
        shlq    $3, %rax
        leaq    OFF_LEFT(%rbp), %rcx
        movsd   %xmm0, (%rcx,%rax)
        leaq    OFF_RIGHT(%rbp), %rcx
        movsd   %xmm1, (%rcx,%rax)

        incq    %r13
        cmpq    $7, %r13
        jl      .Lwk

        /* floors on rho and p */
        movsd   S_SMALLD(%rbp), %xmm0
        movsd   S_SMALLP(%rbp), %xmm1
        movsd   OFF_LEFT+0(%rbp), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, OFF_LEFT+0(%rbp)
        movsd   OFF_LEFT+32(%rbp), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, OFF_LEFT+32(%rbp)
        movsd   OFF_RIGHT+0(%rbp), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, OFF_RIGHT+0(%rbp)
        movsd   OFF_RIGHT+32(%rbp), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, OFF_RIGHT+32(%rbp)

        /* --------- steps 3/4: face c, only for c >= 0 --------- */
        movq    S_C(%rbp), %rbx
        testq   %rbx, %rbx
        js      .Lnoface

        movsd   S_TINY(%rbp), %xmm7
        movsd   OFF_PREVR+0(%rbp), %xmm0
        comisd  %xmm7, %xmm0
        jb      .Lzero
        movsd   OFF_PREVR+32(%rbp), %xmm0
        comisd  %xmm7, %xmm0
        jb      .Lzero
        movsd   OFF_LEFT+0(%rbp), %xmm0
        comisd  %xmm7, %xmm0
        jb      .Lzero
        movsd   OFF_LEFT+32(%rbp), %xmm0
        comisd  %xmm7, %xmm0
        jb      .Lzero
        jmp     .Lstates

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, OFF_F+0(%rbp)
        movsd   %xmm0, OFF_F+8(%rbp)
        movsd   %xmm0, OFF_F+16(%rbp)
        movsd   %xmm0, OFF_F+24(%rbp)
        movsd   %xmm0, OFF_F+32(%rbp)
        jmp     .Lvisc

.Lstates:
        /* sound speeds, signal speeds */
        movsd   OFF_PREVR+40(%rbp), %xmm0
        mulsd   OFF_PREVR+32(%rbp), %xmm0
        divsd   OFF_PREVR+0(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0                /* cL */
        movsd   OFF_LEFT+40(%rbp), %xmm1
        mulsd   OFF_LEFT+32(%rbp), %xmm1
        divsd   OFF_LEFT+0(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1                /* cR */
        movsd   OFF_PREVR+8(%rbp), %xmm2    /* uL */
        movsd   OFF_LEFT+8(%rbp), %xmm3     /* uR */
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        minsd   %xmm5, %xmm4
        movsd   %xmm4, S_SL(%rbp)
        movapd  %xmm2, %xmm4
        addsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        addsd   %xmm1, %xmm5
        maxsd   %xmm5, %xmm4
        movsd   %xmm4, S_SR(%rbp)

        /* ---- U_L and F_L from PREVR (inlined, no calls) ---- */
        leaq    OFF_PREVR(%rbp), %r14
        leaq    OFF_UL(%rbp), %r15
        leaq    OFF_FL(%rbp), %r9
        movsd   (%r14), %xmm0               /* rho */
        movsd   8(%r14), %xmm1              /* u */
        movsd   16(%r14), %xmm2             /* v */
        movsd   24(%r14), %xmm3             /* w */
        movsd   32(%r14), %xmm4             /* p */
        movsd   %xmm0, (%r15)
        movapd  %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 8(%r15)
        movapd  %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 16(%r15)
        movapd  %xmm0, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 24(%r15)
        movapd  %xmm1, %xmm5
        mulsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5
        mulsd   .LC05(%rip), %xmm5
        addsd   48(%r14), %xmm5
        movsd   %xmm5, 32(%r15)
        movsd   (%r15), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, (%r9)
        movsd   8(%r15), %xmm5
        mulsd   %xmm1, %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 8(%r9)
        movsd   16(%r15), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 16(%r9)
        movsd   24(%r15), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 24(%r9)
        movsd   32(%r15), %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 32(%r9)

        /* ---- U_R and F_R from LEFT ---- */
        leaq    OFF_LEFT(%rbp), %r14
        leaq    OFF_UR(%rbp), %r15
        leaq    OFF_FR(%rbp), %r9
        movsd   (%r14), %xmm0
        movsd   8(%r14), %xmm1
        movsd   16(%r14), %xmm2
        movsd   24(%r14), %xmm3
        movsd   32(%r14), %xmm4
        movsd   %xmm0, (%r15)
        movapd  %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 8(%r15)
        movapd  %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 16(%r15)
        movapd  %xmm0, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 24(%r15)
        movapd  %xmm1, %xmm5
        mulsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5
        mulsd   .LC05(%rip), %xmm5
        addsd   48(%r14), %xmm5
        movsd   %xmm5, 32(%r15)
        movsd   (%r15), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, (%r9)
        movsd   8(%r15), %xmm5
        mulsd   %xmm1, %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 8(%r9)
        movsd   16(%r15), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 16(%r9)
        movsd   24(%r15), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 24(%r9)
        movsd   32(%r15), %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 32(%r9)

        /* hybrid HLL when an adjacent cell is flagged as a shock */
        cmpq    $0, S_HYBRID(%rbp)
        je      .Lhllc
        movq    S_SHOCK(%rbp), %rax
        cmpq    $0, (%rax,%rbx,8)           /* shock[(c-1)+1] */
        jne     .Lhll
        cmpq    $0, 8(%rax,%rbx,8)          /* shock[c+1] */
        jne     .Lhll
        jmp     .Lhllc

/* ---------------------- HLL ---------------------- */
.Lhll:
        xorpd   %xmm7, %xmm7
        movsd   S_SL(%rbp), %xmm0
        comisd  %xmm7, %xmm0
        ja      .LuFL                       /* SL > 0 */
        movsd   S_SR(%rbp), %xmm0
        comisd  %xmm7, %xmm0
        jb      .LuFR                       /* SR < 0 */
        movsd   S_SR(%rbp), %xmm6
        movsd   S_SL(%rbp), %xmm5
        movapd  %xmm6, %xmm4
        mulsd   %xmm5, %xmm4                /* SR*SL */
        movapd  %xmm6, %xmm3
        subsd   %xmm5, %xmm3                /* SR-SL */
        xorl    %eax, %eax
.Lhllq:
        movsd   OFF_FL(%rbp,%rax,8), %xmm0
        mulsd   %xmm6, %xmm0
        movsd   OFF_FR(%rbp,%rax,8), %xmm1
        mulsd   %xmm5, %xmm1
        subsd   %xmm1, %xmm0
        movsd   OFF_UR(%rbp,%rax,8), %xmm1
        subsd   OFF_UL(%rbp,%rax,8), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, OFF_F(%rbp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lhllq
        jmp     .Lvisc

.LuFL:
        xorl    %eax, %eax
.LuFLq:
        movsd   OFF_FL(%rbp,%rax,8), %xmm0
        movsd   %xmm0, OFF_F(%rbp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .LuFLq
        jmp     .Lvisc

.LuFR:
        xorl    %eax, %eax
.LuFRq:
        movsd   OFF_FR(%rbp,%rax,8), %xmm0
        movsd   %xmm0, OFF_F(%rbp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .LuFRq
        jmp     .Lvisc

/* ---------------------- HLLC ---------------------- */
.Lhllc:
        xorpd   %xmm7, %xmm7
        movsd   S_SL(%rbp), %xmm0
        comisd  %xmm7, %xmm0
        jae     .LuFL                       /* SL >= 0 */
        movsd   S_SR(%rbp), %xmm0
        comisd  %xmm7, %xmm0
        jb      .LuFR                       /* SR < 0 */

        movsd   S_SL(%rbp), %xmm0
        subsd   OFF_PREVR+8(%rbp), %xmm0
        mulsd   OFF_PREVR+0(%rbp), %xmm0    /* lm = rho_L*(SL-uL) */
        movsd   S_SR(%rbp), %xmm1
        subsd   OFF_LEFT+8(%rbp), %xmm1
        mulsd   OFF_LEFT+0(%rbp), %xmm1     /* rm = rho_R*(SR-uR) */

        movapd  %xmm1, %xmm2
        mulsd   OFF_LEFT+8(%rbp), %xmm2     /* rm*uR */
        movapd  %xmm0, %xmm3
        mulsd   OFF_PREVR+8(%rbp), %xmm3    /* lm*uL */
        subsd   %xmm3, %xmm2
        addsd   OFF_PREVR+32(%rbp), %xmm2
        subsd   OFF_LEFT+32(%rbp), %xmm2
        movapd  %xmm1, %xmm3
        subsd   %xmm0, %xmm3                /* rm - lm */
        divsd   %xmm3, %xmm2                /* qs */
        movsd   %xmm2, S_QS(%rbp)

        movapd  %xmm2, %xmm4
        subsd   OFF_PREVR+8(%rbp), %xmm4
        mulsd   %xmm0, %xmm4
        addsd   OFF_PREVR+32(%rbp), %xmm4   /* ps */
        movsd   %xmm4, S_PS(%rbp)

        xorpd   %xmm7, %xmm7
        comisd  %xmm7, %xmm2                /* qs vs 0 */
        jb      .LselR
        leaq    OFF_PREVR(%rbp), %r14       /* K = L */
        leaq    OFF_FL(%rbp), %r9
        leaq    OFF_UL(%rbp), %r15
        movsd   S_SL(%rbp), %xmm0
        movsd   %xmm0, S_S(%rbp)
        jmp     .Lseld
.LselR:
        leaq    OFF_LEFT(%rbp), %r14        /* K = R */
        leaq    OFF_FR(%rbp), %r9
        leaq    OFF_UR(%rbp), %r15
        movsd   S_SR(%rbp), %xmm0
        movsd   %xmm0, S_S(%rbp)
.Lseld:
        movsd   S_S(%rbp), %xmm0
        subsd   8(%r14), %xmm0              /* nk = S - u_K */
        movsd   %xmm0, S_NK(%rbp)
        movsd   S_S(%rbp), %xmm1
        subsd   S_QS(%rbp), %xmm1           /* dk = S - qs */
        movsd   %xmm1, S_DK(%rbp)
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                /* nk/dk */

        movsd   (%r14), %xmm3
        mulsd   %xmm2, %xmm3                /* Us0 = rho_K*nk/dk */
        movsd   %xmm3, OFF_US+0(%rbp)
        movapd  %xmm3, %xmm4
        mulsd   S_QS(%rbp), %xmm4           /* Us1 */
        movsd   %xmm4, OFF_US+8(%rbp)
        movsd   16(%r15), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, OFF_US+16(%rbp)
        movsd   24(%r15), %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, OFF_US+24(%rbp)
        movsd   32(%r15), %xmm7
        mulsd   S_NK(%rbp), %xmm7
        movsd   S_PS(%rbp), %xmm0
        mulsd   S_QS(%rbp), %xmm0
        addsd   %xmm0, %xmm7
        movsd   32(%r14), %xmm0
        mulsd   8(%r14), %xmm0              /* p_K*u_K */
        subsd   %xmm0, %xmm7
        divsd   S_DK(%rbp), %xmm7
        movsd   %xmm7, OFF_US+32(%rbp)

        /* F = F_K + S*(Us - U_K) */
        movsd   S_S(%rbp), %xmm8
        xorl    %eax, %eax
.Lhllcq:
        movsd   OFF_US(%rbp,%rax,8), %xmm0
        subsd   (%r15,%rax,8), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   (%r9,%rax,8), %xmm0
        movsd   %xmm0, OFF_F(%rbp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lhllcq
        jmp     .Lvisc

/* ---------- step 4: artificial viscosity, then store ---------- */
.Lvisc:
        movsd   S_CVISC(%rbp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jp      .Lviscdo
        je      .Lstore
.Lviscdo:
        movq    S_C(%rbp), %rbx
        leaq    3(%rbx), %rax
        imulq   $56, %rax, %rax
        addq    S_Q(%rbp), %rax
        movq    %rax, %r14                  /* B = cell c */
        leaq    -56(%rax), %r15             /* A = cell c-1 */

        movsd   8(%r15), %xmm2
        subsd   8(%r14), %xmm2
        xorpd   %xmm3, %xmm3
        maxsd   %xmm3, %xmm2
        mulsd   S_CVISC(%rbp), %xmm2        /* nu */

        movsd   (%r15), %xmm0
        subsd   (%r14), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   OFF_F+0(%rbp), %xmm0
        movsd   %xmm0, OFF_F+0(%rbp)

        movsd   (%r15), %xmm0
        mulsd   8(%r15), %xmm0
        movsd   (%r14), %xmm1
        mulsd   8(%r14), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm2, %xmm0
        addsd   OFF_F+8(%rbp), %xmm0
        movsd   %xmm0, OFF_F+8(%rbp)

        movsd   (%r15), %xmm0
        mulsd   16(%r15), %xmm0
        movsd   (%r14), %xmm1
        mulsd   16(%r14), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm2, %xmm0
        addsd   OFF_F+16(%rbp), %xmm0
        movsd   %xmm0, OFF_F+16(%rbp)

        movsd   (%r15), %xmm0
        mulsd   24(%r15), %xmm0
        movsd   (%r14), %xmm1
        mulsd   24(%r14), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm2, %xmm0
        addsd   OFF_F+24(%rbp), %xmm0
        movsd   %xmm0, OFF_F+24(%rbp)

        movsd   8(%r15), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r15), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r15), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%r15), %xmm0
        mulsd   .LC05(%rip), %xmm0
        addsd   48(%r15), %xmm0             /* C_A[4] */
        movsd   8(%r14), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%r14), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        movsd   24(%r14), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        mulsd   (%r14), %xmm1
        mulsd   .LC05(%rip), %xmm1
        addsd   48(%r14), %xmm1             /* C_B[4] */
        subsd   %xmm1, %xmm0
        mulsd   %xmm2, %xmm0
        addsd   OFF_F+32(%rbp), %xmm0
        movsd   %xmm0, OFF_F+32(%rbp)

.Lstore:
        movq    S_C(%rbp), %rbx
        movq    S_FLUX(%rbp), %rax
        imulq   $40, %rbx, %rcx
        addq    %rcx, %rax
        movsd   OFF_F+0(%rbp), %xmm0
        movsd   %xmm0, (%rax)
        movsd   OFF_F+8(%rbp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   OFF_F+16(%rbp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   OFF_F+24(%rbp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   OFF_F+32(%rbp), %xmm0
        movsd   %xmm0, 32(%rax)

.Lnoface:
        /* right[c] becomes right[c-1] for the next face */
        movsd   OFF_RIGHT+0(%rbp), %xmm0
        movsd   %xmm0, OFF_PREVR+0(%rbp)
        movsd   OFF_RIGHT+8(%rbp), %xmm0
        movsd   %xmm0, OFF_PREVR+8(%rbp)
        movsd   OFF_RIGHT+16(%rbp), %xmm0
        movsd   %xmm0, OFF_PREVR+16(%rbp)
        movsd   OFF_RIGHT+24(%rbp), %xmm0
        movsd   %xmm0, OFF_PREVR+24(%rbp)
        movsd   OFF_RIGHT+32(%rbp), %xmm0
        movsd   %xmm0, OFF_PREVR+32(%rbp)
        movsd   OFF_RIGHT+40(%rbp), %xmm0
        movsd   %xmm0, OFF_PREVR+40(%rbp)
        movsd   OFF_RIGHT+48(%rbp), %xmm0
        movsd   %xmm0, OFF_PREVR+48(%rbp)

        movq    S_C(%rbp), %rbx
        incq    %rbx
        cmpq    S_N(%rbp), %rbx
        jle     .Lcell

        movq    %rbp, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align  16
.LCabs:   .quad 0x7fffffffffffffff
          .quad 0x7fffffffffffffff
        .align  8
.LC1:     .double 1.0
.LC3:     .double 3.0
.LC4:     .double 4.0
.LC5:     .double 5.0
.LC6:     .double 6.0
.LC7:     .double 7.0
.LC11:    .double 11.0
.LC05:    .double 0.5
.LC025:   .double 0.25
.LC01:    .double 0.1
.LC03:    .double 0.3
.LC06:    .double 0.6
.LC010:   .double 0.10
.LC050:   .double 0.50
.LC075:   .double 0.75
.LC085:   .double 0.85
.LC1312:  .double 13.0 / 12.0
.LCe36:   .double 1e-36
.LCe99:   .double 1e-99
        .section .note.GNU-stack,"",@progbits
