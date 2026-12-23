/*  spark_faceflux -- x86-64 assembly (GNU assembler, AT&T syntax, SysV ABI)
 *
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux);
 *
 *  q[7*(i+4)+v] : primitive state of cell i (v = 0..6):
 *                   0 density, 1 x-vel, 2 y-vel, 3 z-vel,
 *                   4 pressure, 5 gamma, 6 internal energy per volume
 *  shock[i+1]   : shock flag of cell i (-1 <= i <= n)
 *  flux[5*f+v]  : flux of face f (0 <= f <= n)
 *
 *  Callee-saved registers used: %rbx = current cell c
 *                               %r13 = shock + 8 (flag of cell i at 8*i(%r13))
 *                               %r14 = flux
 *                               %r15 = n
 *
 *  Frame layout:  the saved registers are pushed first, then %rbp is set to
 *  the resulting %rsp, so saved %r15..%rbx and the caller's %rbp live at
 *  0..32(%rbp) while all locals use negative offsets only.
 *
 *  Stack frame (offsets from %rbp):
 *   -64  .. -16  : right face state of cell c-1  (PREVR: rho,u,v,w,p,gamma,eint)
 *   -128 .. -80  : left  face state of cell c    (CURL)
 *   -192 .. -144 : right face state of cell c    (CURR)
 *   -256 .. -224 : conserved vector UL (5)
 *   -320 .. -288 : conserved vector UR (5)
 *   -384 .. -352 : physical flux FL (5)
 *   -448 .. -416 : physical flux FR (5)
 *   -512 .. -480 : star state US (5)
 *   -576 .. -544 : face flux FS (5)
 *   -584 csL   -592 csR   -600 SL   -608 SR   -616 qs   -624 ps
 *   -632 coef  -640 1-coef
 *   -648 b1 -656 b2 -664 b3 -672 c1 -680 c2 -688 c3
 *   -696 s2  -704 vr  -712 vl  -720 S  -728 SR*SL
 *   -736 hybrid  -744 tiny  -752 smalldens  -760 smallpres  -768 cvisc
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r13
        pushq   %r14
        pushq   %r15
        movq    %rsp, %rbp
        subq    $0x3C0, %rsp

        movq    %rdi, %r15              /* n */
        movq    %rdx, %r13              /* shock */
        movq    %r8,  %r14              /* flux */
        movq    %rcx, -736(%rbp)        /* hybrid */
        movsd   %xmm0, -744(%rbp)       /* tiny */
        movsd   %xmm1, -752(%rbp)       /* smalldens */
        movsd   %xmm2, -760(%rbp)       /* smallpres */
        movsd   %xmm3, -768(%rbp)       /* cvisc */
        addq    $8, %r13                /* flag of cell i lives at 8*i(%r13) */
        leaq    168(%rsi), %r10         /* address of cell -1 */
        movq    $-1, %rbx               /* c */

.Lcellloop:

/* ----------------------- 1. flattening -------------------------- */

        movsd   .Lc1(%rip), %xmm8       /* coefficient starts at 1 */
        leaq    -56(%r10), %rax         /* base of cell j = c-1 */
        movl    $3, %r11d               /* j = c-1, c, c+1 */

.Lflatloop:
        movsd   88(%rax), %xmm0         /* p[j+1] */
        subsd   -24(%rax), %xmm0        /* p[j+1] - p[j-1] */
        andpd   .Labsmask(%rip), %xmm0  /* d */
        movsd   144(%rax), %xmm1        /* p[j+2] */
        subsd   -80(%rax), %xmm1        /* p[j+2] - p[j-2] */
        andpd   .Labsmask(%rip), %xmm1
        maxsd   .Lc1e99(%rip), %xmm1    /* denominator >= 1e-99 */
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* beta */
        movsd   40(%rax), %xmm3         /* gamma[j] */
        mulsd   32(%rax), %xmm3         /* gamma[j]*p[j] */
        divsd   %xmm3, %xmm0            /* z */
        movsd   64(%rax), %xmm4         /* u[j+1] */
        comisd  -48(%rax), %xmm4        /* u[j+1] ? u[j-1] */
        jb      .Lflatcalc
        movsd   .Lc1(%rip), %xmm5       /* value = 1 */
        jmp     .Lflatmin

.Lflatcalc:
        movsd   .Lc085(%rip), %xmm5
        subsd   %xmm2, %xmm5            /* 0.85 - beta */
        movsd   .Lc085(%rip), %xmm6
        subsd   .Lc075(%rip), %xmm6     /* 0.85 - 0.75 */
        divsd   %xmm6, %xmm5
        maxsd   .Lc0(%rip), %xmm5
        minsd   .Lc1(%rip), %xmm5       /* clamped to 0..1 */
        movsd   .Lc075(%rip), %xmm6
        subsd   %xmm0, %xmm6            /* 0.75 - z */
        movsd   .Lc075(%rip), %xmm7
        subsd   .Lc025(%rip), %xmm7     /* 0.75 - 0.25 */
        divsd   %xmm7, %xmm6
        minsd   .Lc1(%rip), %xmm6       /* capped at 1 */
        maxsd   %xmm6, %xmm5            /* larger of the two */

.Lflatmin:
        minsd   %xmm5, %xmm8
        addq    $56, %rax
        decl    %r11d
        jnz     .Lflatloop

        movsd   %xmm8, -632(%rbp)       /* coefficient */
        movsd   .Lc1(%rip), %xmm0
        subsd   %xmm8, %xmm0
        movsd   %xmm0, -640(%rbp)       /* 1 - coefficient */

/* ----------------- 2. WENO reconstruction ----------------------- */

        xorq    %rcx, %rcx              /* variable index v = 0..6 */

.Lwnloop:
        movsd   -112(%r10,%rcx,8), %xmm8
        movsd   -56(%r10,%rcx,8), %xmm9
        movsd   0(%r10,%rcx,8), %xmm10
        movsd   56(%r10,%rcx,8), %xmm11
        movsd   112(%r10,%rcx,8), %xmm12
        movsd   %xmm10, -696(%rbp)      /* s2 */

        /* b1 = 13/12 (s0-2 s1+s2)^2 + 1/4 (s0-4 s1+3 s2)^2 */
        movsd   %xmm9, %xmm0
        addsd   %xmm9, %xmm0
        movsd   %xmm8, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm10, %xmm1
        mulsd   %xmm1, %xmm1
        movsd   %xmm1, %xmm2
        movsd   %xmm9, %xmm3
        mulsd   .Lc4(%rip), %xmm3
        movsd   %xmm8, %xmm4
        subsd   %xmm3, %xmm4
        movsd   %xmm10, %xmm5
        mulsd   .Lc3(%rip), %xmm5
        addsd   %xmm5, %xmm4
        mulsd   %xmm4, %xmm4
        mulsd   .Lc1312(%rip), %xmm2
        mulsd   .Lc025(%rip), %xmm4
        addsd   %xmm4, %xmm2
        movsd   %xmm2, -648(%rbp)       /* b1 */

        /* b2 = 13/12 (s1-2 s2+s3)^2 + 1/4 (s1-s3)^2 */
        movsd   %xmm10, %xmm0
        addsd   %xmm10, %xmm0
        movsd   %xmm9, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm11, %xmm1
        mulsd   %xmm1, %xmm1
        movsd   %xmm9, %xmm2
        subsd   %xmm11, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .Lc1312(%rip), %xmm1
        mulsd   .Lc025(%rip), %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, -656(%rbp)       /* b2 */

        /* b3 = 13/12 (s2-2 s3+s4)^2 + 1/4 (3 s2-4 s3+s4)^2 */
        movsd   %xmm11, %xmm0
        addsd   %xmm11, %xmm0
        movsd   %xmm10, %xmm1
        subsd   %xmm0, %xmm1
        addsd   %xmm12, %xmm1
        mulsd   %xmm1, %xmm1
        movsd   %xmm10, %xmm2
        mulsd   .Lc3(%rip), %xmm2
        movsd   %xmm11, %xmm3
        mulsd   .Lc4(%rip), %xmm3
        subsd   %xmm3, %xmm2
        addsd   %xmm12, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .Lc1312(%rip), %xmm1
        mulsd   .Lc025(%rip), %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, -664(%rbp)       /* b3 */

        /* tau = |b1 - b3|, c_k = 1 + tau/(b_k + 1e-36) */
        movsd   -648(%rbp), %xmm13
        subsd   -664(%rbp), %xmm13
        andpd   .Labsmask(%rip), %xmm13
        movsd   -648(%rbp), %xmm0
        addsd   .Lc1e36(%rip), %xmm0
        movsd   %xmm13, %xmm1
        divsd   %xmm0, %xmm1
        addsd   .Lc1(%rip), %xmm1
        movsd   %xmm1, -672(%rbp)       /* c1 */
        movsd   -656(%rbp), %xmm0
        addsd   .Lc1e36(%rip), %xmm0
        movsd   %xmm13, %xmm1
        divsd   %xmm0, %xmm1
        addsd   .Lc1(%rip), %xmm1
        movsd   %xmm1, -680(%rbp)       /* c2 */
        movsd   -664(%rbp), %xmm0
        addsd   .Lc1e36(%rip), %xmm0
        movsd   %xmm13, %xmm1
        divsd   %xmm0, %xmm1
        addsd   .Lc1(%rip), %xmm1
        movsd   %xmm1, -688(%rbp)       /* c3 */

        /* right-face candidates */
        movsd   %xmm8, %xmm0
        addsd   %xmm8, %xmm0
        movsd   %xmm9, %xmm1
        mulsd   .Lc7(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   %xmm10, %xmm1
        mulsd   .Lc11(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   .Lc6(%rip), %xmm0        /* p1 = (2 s0 - 7 s1 + 11 s2)/6 */
        movsd   %xmm10, %xmm1
        mulsd   .Lc5(%rip), %xmm1
        subsd   %xmm9, %xmm1
        movsd   %xmm11, %xmm2
        addsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm1
        divsd   .Lc6(%rip), %xmm1        /* p2 = (-s1 + 5 s2 + 2 s3)/6 */
        movsd   %xmm10, %xmm2
        addsd   %xmm10, %xmm2
        movsd   %xmm11, %xmm3
        mulsd   .Lc5(%rip), %xmm3
        addsd   %xmm3, %xmm2
        subsd   %xmm12, %xmm2
        divsd   .Lc6(%rip), %xmm2        /* p3 = (2 s2 + 5 s3 - s4)/6 */
        movsd   .Lc01(%rip), %xmm3
        mulsd   -672(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   .Lc06(%rip), %xmm4
        mulsd   -680(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        addsd   %xmm4, %xmm3
        movsd   .Lc03(%rip), %xmm4
        mulsd   -688(%rbp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   %xmm4, %xmm3             /* numerator */
        movsd   .Lc01(%rip), %xmm4
        mulsd   -672(%rbp), %xmm4
        movsd   .Lc06(%rip), %xmm5
        mulsd   -680(%rbp), %xmm5
        addsd   %xmm5, %xmm4
        movsd   .Lc03(%rip), %xmm5
        mulsd   -688(%rbp), %xmm5
        addsd   %xmm5, %xmm4             /* denominator */
        divsd   %xmm4, %xmm3
        movsd   %xmm3, -704(%rbp)        /* raw right value */

        /* left-face candidates */
        movsd   %xmm9, %xmm0
        mulsd   .Lc5(%rip), %xmm0
        subsd   %xmm8, %xmm0
        movsd   %xmm10, %xmm1
        addsd   %xmm10, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .Lc6(%rip), %xmm0        /* l1 = (-s0 + 5 s1 + 2 s2)/6 */
        movsd   %xmm9, %xmm1
        addsd   %xmm9, %xmm1
        movsd   %xmm10, %xmm2
        mulsd   .Lc5(%rip), %xmm2
        addsd   %xmm2, %xmm1
        subsd   %xmm11, %xmm1
        divsd   .Lc6(%rip), %xmm1        /* l2 = (2 s1 + 5 s2 - s3)/6 */
        movsd   %xmm10, %xmm2
        mulsd   .Lc11(%rip), %xmm2
        movsd   %xmm11, %xmm3
        mulsd   .Lc7(%rip), %xmm3
        subsd   %xmm3, %xmm2
        movsd   %xmm12, %xmm3
        addsd   %xmm12, %xmm3
        addsd   %xmm3, %xmm2
        divsd   .Lc6(%rip), %xmm2        /* l3 = (11 s2 - 7 s3 + 2 s4)/6 */
        movsd   .Lc03(%rip), %xmm3
        mulsd   -672(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   .Lc06(%rip), %xmm4
        mulsd   -680(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        addsd   %xmm4, %xmm3
        movsd   .Lc01(%rip), %xmm4
        mulsd   -688(%rbp), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   %xmm4, %xmm3
        movsd   .Lc03(%rip), %xmm4
        mulsd   -672(%rbp), %xmm4
        movsd   .Lc06(%rip), %xmm5
        mulsd   -680(%rbp), %xmm5
        addsd   %xmm5, %xmm4
        movsd   .Lc01(%rip), %xmm5
        mulsd   -688(%rbp), %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm4, %xmm3
        movsd   %xmm3, -712(%rbp)        /* raw left value */

        /* mix with cell value and monotonicity test */
        movsd   -632(%rbp), %xmm0
        mulsd   -704(%rbp), %xmm0
        movsd   -640(%rbp), %xmm1
        mulsd   -696(%rbp), %xmm1
        addsd   %xmm1, %xmm0             /* R */
        movsd   -632(%rbp), %xmm2
        mulsd   -712(%rbp), %xmm2
        movsd   -640(%rbp), %xmm3
        mulsd   -696(%rbp), %xmm3
        addsd   %xmm3, %xmm2             /* L */
        movsd   %xmm0, %xmm4
        subsd   -696(%rbp), %xmm4        /* R - s2 */
        movsd   -696(%rbp), %xmm5
        subsd   %xmm2, %xmm5             /* s2 - L */
        mulsd   %xmm5, %xmm4
        comisd  .Lc0(%rip), %xmm4
        jbe     .Lwn_s2
        movsd   %xmm2, -128(%rbp,%rcx,8)
        movsd   %xmm0, -192(%rbp,%rcx,8)
        jmp     .Lwn_next

.Lwn_s2:
        movsd   -696(%rbp), %xmm6
        movsd   %xmm6, -128(%rbp,%rcx,8)
        movsd   %xmm6, -192(%rbp,%rcx,8)

.Lwn_next:
        addq    $1, %rcx
        cmpq    $7, %rcx
        jl      .Lwnloop

        /* floors */
        movsd   -128(%rbp), %xmm0
        maxsd   -752(%rbp), %xmm0
        movsd   %xmm0, -128(%rbp)
        movsd   -192(%rbp), %xmm0
        maxsd   -752(%rbp), %xmm0
        movsd   %xmm0, -192(%rbp)
        movsd   -96(%rbp), %xmm0
        maxsd   -760(%rbp), %xmm0
        movsd   %xmm0, -96(%rbp)
        movsd   -160(%rbp), %xmm0
        maxsd   -760(%rbp), %xmm0
        movsd   %xmm0, -160(%rbp)

/* ------------------------ 3. Riemann ----------------------------- */

        testq   %rbx, %rbx
        js      .Lafterflux

        movsd   -64(%rbp), %xmm7
        comisd  .Lc0(%rip), %xmm7
        jbe     .Lchk1
        comisd  -744(%rbp), %xmm7
        jb      .Lzeroflux
.Lchk1:
        movsd   -32(%rbp), %xmm7
        comisd  .Lc0(%rip), %xmm7
        jbe     .Lchk2
        comisd  -744(%rbp), %xmm7
        jb      .Lzeroflux
.Lchk2:
        movsd   -128(%rbp), %xmm7
        comisd  .Lc0(%rip), %xmm7
        jbe     .Lchk3
        comisd  -744(%rbp), %xmm7
        jb      .Lzeroflux
.Lchk3:
        movsd   -96(%rbp), %xmm7
        comisd  .Lc0(%rip), %xmm7
        jbe     .Lsolve
        comisd  -744(%rbp), %xmm7
        jb      .Lzeroflux

.Lsolve:
        /* sound speeds */
        movsd   -24(%rbp), %xmm0
        mulsd   -32(%rbp), %xmm0
        divsd   -64(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, -584(%rbp)       /* csL */
        movsd   -88(%rbp), %xmm0
        mulsd   -96(%rbp), %xmm0
        divsd   -128(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, -592(%rbp)       /* csR */

        /* conserved vector and physical flux, left side */
        movsd   -56(%rbp), %xmm2
        movsd   -48(%rbp), %xmm3
        movsd   -40(%rbp), %xmm4
        movsd   %xmm2, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm4, %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        movsd   -64(%rbp), %xmm7
        mulsd   %xmm5, %xmm7
        mulsd   .Lc05(%rip), %xmm7
        addsd   -16(%rbp), %xmm7         /* E */
        movsd   %xmm7, -224(%rbp)        /* UL[4] */
        movsd   -64(%rbp), %xmm0
        movsd   %xmm0, -256(%rbp)        /* UL[0] */
        mulsd   %xmm2, %xmm0
        movsd   %xmm0, -248(%rbp)        /* UL[1] */
        movsd   -64(%rbp), %xmm1
        mulsd   %xmm3, %xmm1
        movsd   %xmm1, -240(%rbp)        /* UL[2] */
        movsd   -64(%rbp), %xmm1
        mulsd   %xmm4, %xmm1
        movsd   %xmm1, -232(%rbp)        /* UL[3] */
        movsd   %xmm0, -384(%rbp)        /* FL[0] */
        movsd   %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   -32(%rbp), %xmm5
        movsd   %xmm5, -376(%rbp)        /* FL[1] */
        movsd   %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, -368(%rbp)        /* FL[2] */
        movsd   %xmm0, %xmm6
        mulsd   %xmm4, %xmm6
        movsd   %xmm6, -360(%rbp)        /* FL[3] */
        movsd   %xmm7, %xmm5
        addsd   -32(%rbp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, -352(%rbp)        /* FL[4] */

        /* conserved vector and physical flux, right side */
        movsd   -120(%rbp), %xmm2
        movsd   -112(%rbp), %xmm3
        movsd   -104(%rbp), %xmm4
        movsd   %xmm2, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm4, %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        movsd   -128(%rbp), %xmm7
        mulsd   %xmm5, %xmm7
        mulsd   .Lc05(%rip), %xmm7
        addsd   -80(%rbp), %xmm7
        movsd   %xmm7, -288(%rbp)        /* UR[4] */
        movsd   -128(%rbp), %xmm0
        movsd   %xmm0, -320(%rbp)        /* UR[0] */
        mulsd   %xmm2, %xmm0
        movsd   %xmm0, -312(%rbp)        /* UR[1] */
        movsd   -128(%rbp), %xmm1
        mulsd   %xmm3, %xmm1
        movsd   %xmm1, -304(%rbp)        /* UR[2] */
        movsd   -128(%rbp), %xmm1
        mulsd   %xmm4, %xmm1
        movsd   %xmm1, -296(%rbp)        /* UR[3] */
        movsd   %xmm0, -448(%rbp)        /* FR[0] */
        movsd   %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   -96(%rbp), %xmm5
        movsd   %xmm5, -440(%rbp)        /* FR[1] */
        movsd   %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, -432(%rbp)        /* FR[2] */
        movsd   %xmm0, %xmm6
        mulsd   %xmm4, %xmm6
        movsd   %xmm6, -424(%rbp)        /* FR[3] */
        movsd   %xmm7, %xmm5
        addsd   -96(%rbp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, -416(%rbp)        /* FR[4] */

        /* Davis wave-speed estimates */
        movsd   -56(%rbp), %xmm0
        subsd   -584(%rbp), %xmm0
        movsd   -120(%rbp), %xmm1
        subsd   -592(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, -600(%rbp)        /* SL */
        movsd   -56(%rbp), %xmm0
        addsd   -584(%rbp), %xmm0
        movsd   -120(%rbp), %xmm1
        addsd   -592(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, -608(%rbp)        /* SR */

        /* hybrid / non-hybrid selection */
        cmpq    $0, -736(%rbp)
        je      .Lnonhyb
        movq    -8(%r13,%rbx,8), %rax    /* shock flag of cell f-1 */
        orq     (%r13,%rbx,8), %rax      /* shock flag of cell f */
        je      .Lnonhyb
        movsd   -600(%rbp), %xmm0
        comisd  .Lc0(%rip), %xmm0
        ja      .LfluxFL
        movsd   -608(%rbp), %xmm0
        comisd  .Lc0(%rip), %xmm0
        jb      .LfluxFR
        jmp     .Lhll

.Lnonhyb:
        movsd   -600(%rbp), %xmm0
        comisd  .Lc0(%rip), %xmm0
        jae     .LfluxFL

        movsd   -608(%rbp), %xmm0
        subsd   -120(%rbp), %xmm0        /* SR - uR */
        movsd   -600(%rbp), %xmm2
        subsd   -56(%rbp), %xmm2         /* SL - uL */
        movsd   -128(%rbp), %xmm1
        mulsd   %xmm0, %xmm1             /* rhoR(SR-uR) */
        movsd   -64(%rbp), %xmm3
        mulsd   %xmm2, %xmm3             /* rhoL(SL-uL) */
        movsd   %xmm1, %xmm4
        subsd   %xmm3, %xmm4             /* denominator */
        movsd   -128(%rbp), %xmm5
        mulsd   -120(%rbp), %xmm5
        mulsd   %xmm0, %xmm5             /* rhoR uR (SR-uR) */
        movsd   -64(%rbp), %xmm6
        mulsd   -56(%rbp), %xmm6
        mulsd   %xmm2, %xmm6             /* rhoL uL (SL-uL) */
        subsd   %xmm6, %xmm5
        addsd   -32(%rbp), %xmm5
        subsd   -96(%rbp), %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, -616(%rbp)        /* qs */
        movsd   %xmm5, %xmm6
        subsd   -56(%rbp), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   -32(%rbp), %xmm6
        movsd   %xmm6, -624(%rbp)        /* ps */

        comisd  .Lc0(%rip), %xmm5
        jae     .LstarL
        movsd   -608(%rbp), %xmm0
        comisd  .Lc0(%rip), %xmm0
        jae     .LstarR
        jmp     .LfluxFR

.LstarL:
        movsd   -600(%rbp), %xmm0
        movsd   %xmm0, -720(%rbp)        /* S */
        movsd   %xmm0, %xmm1
        subsd   -56(%rbp), %xmm1         /* S - uL */
        movsd   %xmm0, %xmm2
        subsd   -616(%rbp), %xmm2        /* S - qs */
        divsd   %xmm2, %xmm1             /* r */
        movsd   -64(%rbp), %xmm3
        mulsd   %xmm1, %xmm3
        movsd   %xmm3, -512(%rbp)        /* US[0] */
        movsd   %xmm3, %xmm4
        mulsd   -616(%rbp), %xmm4
        movsd   %xmm4, -504(%rbp)        /* US[1] */
        movsd   -48(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        mulsd   -64(%rbp), %xmm4
        movsd   %xmm4, -496(%rbp)        /* US[2] */
        movsd   -40(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        mulsd   -64(%rbp), %xmm4
        movsd   %xmm4, -488(%rbp)        /* US[3] */
        movsd   -224(%rbp), %xmm4        /* UL[4] */
        mulsd   %xmm1, %xmm4
        movsd   -624(%rbp), %xmm5
        mulsd   -616(%rbp), %xmm5
        movsd   -32(%rbp), %xmm6
        mulsd   -56(%rbp), %xmm6
        subsd   %xmm6, %xmm5
        divsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        movsd   %xmm4, -480(%rbp)        /* US[4] */
        xorq    %rcx, %rcx
.LffloopL:
        movsd   -512(%rbp,%rcx,8), %xmm0
        subsd   -256(%rbp,%rcx,8), %xmm0
        mulsd   -720(%rbp), %xmm0
        addsd   -384(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, -576(%rbp,%rcx,8)
        addq    $1, %rcx
        cmpq    $5, %rcx
        jl      .LffloopL
        jmp     .Lvisc

.LstarR:
        movsd   -608(%rbp), %xmm0
        movsd   %xmm0, -720(%rbp)        /* S */
        movsd   %xmm0, %xmm1
        subsd   -120(%rbp), %xmm1        /* S - uR */
        movsd   %xmm0, %xmm2
        subsd   -616(%rbp), %xmm2        /* S - qs */
        divsd   %xmm2, %xmm1             /* r */
        movsd   -128(%rbp), %xmm3
        mulsd   %xmm1, %xmm3
        movsd   %xmm3, -512(%rbp)
        movsd   %xmm3, %xmm4
        mulsd   -616(%rbp), %xmm4
        movsd   %xmm4, -504(%rbp)
        movsd   -112(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        mulsd   -128(%rbp), %xmm4
        movsd   %xmm4, -496(%rbp)
        movsd   -104(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        mulsd   -128(%rbp), %xmm4
        movsd   %xmm4, -488(%rbp)
        movsd   -288(%rbp), %xmm4        /* UR[4] */
        mulsd   %xmm1, %xmm4
        movsd   -624(%rbp), %xmm5
        mulsd   -616(%rbp), %xmm5
        movsd   -96(%rbp), %xmm6
        mulsd   -120(%rbp), %xmm6
        subsd   %xmm6, %xmm5
        divsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        movsd   %xmm4, -480(%rbp)
        xorq    %rcx, %rcx
.LffloopR:
        movsd   -512(%rbp,%rcx,8), %xmm0
        subsd   -320(%rbp,%rcx,8), %xmm0
        mulsd   -720(%rbp), %xmm0
        addsd   -448(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, -576(%rbp,%rcx,8)
        addq    $1, %rcx
        cmpq    $5, %rcx
        jl      .LffloopR
        jmp     .Lvisc

.Lhll:
        movsd   -608(%rbp), %xmm0
        subsd   -600(%rbp), %xmm0        /* SR - SL */
        movsd   -608(%rbp), %xmm1
        mulsd   -600(%rbp), %xmm1        /* SR*SL */
        movsd   %xmm1, -728(%rbp)
        xorq    %rcx, %rcx
.Lhllloop:
        movsd   -384(%rbp,%rcx,8), %xmm2
        mulsd   -608(%rbp), %xmm2
        movsd   -448(%rbp,%rcx,8), %xmm3
        mulsd   -600(%rbp), %xmm3
        subsd   %xmm3, %xmm2
        movsd   -320(%rbp,%rcx,8), %xmm3
        subsd   -256(%rbp,%rcx,8), %xmm3
        mulsd   -728(%rbp), %xmm3
        addsd   %xmm3, %xmm2
        divsd   %xmm0, %xmm2
        movsd   %xmm2, -576(%rbp,%rcx,8)
        addq    $1, %rcx
        cmpq    $5, %rcx
        jl      .Lhllloop
        jmp     .Lvisc

.LfluxFL:
        movsd   -384(%rbp), %xmm0
        movsd   %xmm0, -576(%rbp)
        movsd   -376(%rbp), %xmm0
        movsd   %xmm0, -568(%rbp)
        movsd   -368(%rbp), %xmm0
        movsd   %xmm0, -560(%rbp)
        movsd   -360(%rbp), %xmm0
        movsd   %xmm0, -552(%rbp)
        movsd   -352(%rbp), %xmm0
        movsd   %xmm0, -544(%rbp)
        jmp     .Lvisc

.LfluxFR:
        movsd   -448(%rbp), %xmm0
        movsd   %xmm0, -576(%rbp)
        movsd   -440(%rbp), %xmm0
        movsd   %xmm0, -568(%rbp)
        movsd   -432(%rbp), %xmm0
        movsd   %xmm0, -560(%rbp)
        movsd   -424(%rbp), %xmm0
        movsd   %xmm0, -552(%rbp)
        movsd   -416(%rbp), %xmm0
        movsd   %xmm0, -544(%rbp)
        jmp     .Lvisc

.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, -576(%rbp)
        movsd   %xmm0, -568(%rbp)
        movsd   %xmm0, -560(%rbp)
        movsd   %xmm0, -552(%rbp)
        movsd   %xmm0, -544(%rbp)

/* ------------------------ 4. viscosity --------------------------- */

.Lvisc:
        movsd   -48(%r10), %xmm0        /* u of cell f-1 */
        subsd   8(%r10), %xmm0          /* u of cell f */
        maxsd   .Lc0(%rip), %xmm0
        mulsd   -768(%rbp), %xmm0       /* nu */

        movsd   -56(%r10), %xmm1
        subsd   0(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   -576(%rbp), %xmm1
        movsd   %xmm1, -576(%rbp)

        movsd   -56(%r10), %xmm1
        mulsd   -48(%r10), %xmm1
        movsd   0(%r10), %xmm2
        mulsd   8(%r10), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   -568(%rbp), %xmm1
        movsd   %xmm1, -568(%rbp)

        movsd   -56(%r10), %xmm1
        mulsd   -40(%r10), %xmm1
        movsd   0(%r10), %xmm2
        mulsd   16(%r10), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   -560(%rbp), %xmm1
        movsd   %xmm1, -560(%rbp)

        movsd   -56(%r10), %xmm1
        mulsd   -32(%r10), %xmm1
        movsd   0(%r10), %xmm2
        mulsd   24(%r10), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   -552(%rbp), %xmm1
        movsd   %xmm1, -552(%rbp)

        movsd   -48(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   -40(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -32(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -56(%r10), %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   .Lc05(%rip), %xmm2
        addsd   -8(%r10), %xmm2          /* + eint(A) */
        movsd   8(%r10), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   0(%r10), %xmm4
        mulsd   %xmm3, %xmm4
        mulsd   .Lc05(%rip), %xmm4
        addsd   48(%r10), %xmm4          /* + eint(B) */
        subsd   %xmm4, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   -544(%rbp), %xmm2
        movsd   %xmm2, -544(%rbp)

        /* store flux of face f = c */
        movq    %rbx, %rax
        imulq   $40, %rax
        addq    %r14, %rax
        movsd   -576(%rbp), %xmm0
        movsd   %xmm0, 0(%rax)
        movsd   -568(%rbp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   -560(%rbp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   -552(%rbp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   -544(%rbp), %xmm0
        movsd   %xmm0, 32(%rax)

/* ------------------- continue with the next cell ---------------- */

.Lafterflux:
        movsd   -192(%rbp), %xmm0
        movsd   %xmm0, -64(%rbp)
        movsd   -184(%rbp), %xmm0
        movsd   %xmm0, -56(%rbp)
        movsd   -176(%rbp), %xmm0
        movsd   %xmm0, -48(%rbp)
        movsd   -168(%rbp), %xmm0
        movsd   %xmm0, -40(%rbp)
        movsd   -160(%rbp), %xmm0
        movsd   %xmm0, -32(%rbp)
        movsd   -152(%rbp), %xmm0
        movsd   %xmm0, -24(%rbp)
        movsd   -144(%rbp), %xmm0
        movsd   %xmm0, -16(%rbp)

        addq    $1, %rbx
        addq    $56, %r10
        cmpq    %r15, %rbx
        jle     .Lcellloop

        addq    $0x3C0, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .p2align 4
.Labsmask:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .p2align 3
.Lc0:           .double 0.0
.Lc1:           .double 1.0
.Lc025:         .double 0.25
.Lc05:          .double 0.5
.Lc075:         .double 0.75
.Lc085:         .double 0.85
.Lc01:          .double 0.1
.Lc03:          .double 0.3
.Lc06:          .double 0.6
.Lc3:           .double 3.0
.Lc4:           .double 4.0
.Lc5:           .double 5.0
.Lc6:           .double 6.0
.Lc7:           .double 7.0
.Lc11:          .double 11.0
.Lc1312:        .quad 0x3ff1555555555555       /* 13/12 */
.Lc1e36:        .double 1e-36
.Lc1e99:        .double 1e-99
