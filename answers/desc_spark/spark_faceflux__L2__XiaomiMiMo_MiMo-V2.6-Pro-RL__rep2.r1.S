/*
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 *  x86-64 (System V), SSE2 only.  No external calls.
 *
 *  Stack frame (offsets from rbp):
 *      -8   .. -40   saved rbx,r12,r13,r14,r15
 *      -48           n            -56           q
 *      -64           shock        -72           hybrid
 *      -80           tiny         -88           smalldens
 *      -96           smallpres    -104          cvisc
 *      -112          flux
 *      -120          spare
 *      -248 .. -121  reconstruction buffer B   (q+ [0..6], q- [0..6], f_C)
 *      -376 .. -249  reconstruction buffer A
 *      -1384..-872   scratch
 *             -1384  P1,P2,P3,M1,M2,M3,b1,b2,b3,tau5 / W_A[5]
 *             -1344  W_B[5]
 *             -1296  state L (rho,u,v,w,p,gamma,eps)
 *             -1240  state R
 *             -1184  S_L,      -1176  S_R
 *             -1168  U_L[5],   -1120  U_R[5]
 *             -1072  F_L[5],   -1024  F_R[5]
 *              -976  U*L[5],    -928  U*R[5]
 *              -880  q*, -872  p*
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $1344, %rsp

        movq    %rdi, -48(%rbp)                 /* n */
        movq    %rsi, -56(%rbp)                 /* q */
        movq    %rdx, -64(%rbp)                 /* shock */
        movq    %rcx, -72(%rbp)                 /* hybrid */
        movsd   %xmm0, -80(%rbp)                /* tiny */
        movsd   %xmm1, -88(%rbp)                /* smalldens */
        movsd   %xmm2, -96(%rbp)                /* smallpres */
        movsd   %xmm3, -104(%rbp)               /* cvisc */
        movq    %r8,  -112(%rbp)                /* flux */

        xorq    %r12, %r12                      /* f = 0 */

/* ============================== face loop ============================== */
.Lface:
        leaq    -376(%rbp), %rbx                /* buffer A, then buffer B */
        movq    %r12, %rcx
        decq    %rcx                            /* C = f-1 */
        movl    $2, %edi                        /* two cells */

/* ========================= one cell: C in %rcx ========================= */
.Lcell:
        movq    %rcx, %rax
        addq    $4, %rax
        imulq   $56, %rax, %rax
        addq    -56(%rbp), %rax
        movq    %rax, %r15                      /* &q[7*(C+4)] */

        /* ---------------------- flattening f_C ---------------------- */
        movsd   .Lone(%rip), %xmm15             /* min of the three f~_j */
        movq    $-56, %r11                      /* j = C-1, C, C+1 */
        movl    $3, %r9d
.Lflat:
        movq    %r15, %rax
        addq    %r11, %rax                      /* base of cell j */
        movsd   88(%rax), %xmm0                 /* p(j+1) */
        subsd   -24(%rax), %xmm0                /* - p(j-1) */
        andpd   .Labs(%rip), %xmm0              /* dp */
        movsd   144(%rax), %xmm1                /* p(j+2) */
        subsd   -80(%rax), %xmm1                /* - p(j-2) */
        andpd   .Labs(%rip), %xmm1
        maxsd   .Leta(%rip), %xmm1              /* max(eta, .) */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    /* b */
        movsd   40(%rax), %xmm3                 /* gamma(j) */
        mulsd   32(%rax), %xmm3                 /* * p(j) */
        divsd   %xmm3, %xmm0                    /* z = dp/(gamma p) */
        movsd   .Lc085(%rip), %xmm4
        subsd   %xmm2, %xmm4
        divsd   .Lc01(%rip), %xmm4              /* (0.85-b)/(0.85-0.75) */
        movsd   .Lone(%rip), %xmm5
        minsd   %xmm5, %xmm4
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm4                    /* a, clamped to [0,1] */
        movsd   64(%rax), %xmm7                 /* u(j+1) */
        comisd  -48(%rax), %xmm7                /* ? u(j-1) */
        jae     .Lflat_one                      /* not u(j+1)<u(j-1) -> 1 */
        movsd   .Lc075(%rip), %xmm5
        subsd   %xmm0, %xmm5                    /* 0.75 - z */
        addsd   %xmm5, %xmm5                    /* / 0.5 */
        movsd   .Lone(%rip), %xmm6
        minsd   %xmm6, %xmm5
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm5
        maxsd   %xmm5, %xmm4                    /* max(a, .) */
        jmp     .Lflat_min
.Lflat_one:
        movsd   .Lone(%rip), %xmm4
.Lflat_min:
        minsd   %xmm4, %xmm15
        addq    $56, %r11
        decl    %r9d
        jnz     .Lflat
        movsd   %xmm15, 112(%rbx)               /* f_C */

        /* ------------- WENO7 reconstruction, 7 variables ------------ */
        xorq    %r13, %r13                      /* v = 0 */
.Lvar:
        leaq    (%r15,%r13,8), %r14             /* &q(0) of comp v */
        movsd   -112(%r14), %xmm1               /* q(-2) */
        movsd   -56(%r14), %xmm2                /* q(-1) */
        movsd   (%r14), %xmm3                   /* q(0)  */
        movsd   56(%r14), %xmm4                 /* q(1)  */
        movsd   112(%r14), %xmm5                /* q(2)  */

        /* P1 = (1/3)q-2 - (7/6)q-1 + (11/6)q0 */
        movsd   %xmm1, %xmm0
        mulsd   .Lc13(%rip), %xmm0
        movsd   %xmm2, %xmm6
        mulsd   .Lc76(%rip), %xmm6
        subsd   %xmm6, %xmm0
        movsd   %xmm3, %xmm6
        mulsd   .Lc116(%rip), %xmm6
        addsd   %xmm6, %xmm0
        movsd   %xmm0, -1384(%rbp)
        /* P2 = -(1/6)q-1 + (5/6)q0 + (1/3)q1 */
        movsd   %xmm4, %xmm0
        mulsd   .Lc13(%rip), %xmm0
        movsd   %xmm3, %xmm6
        mulsd   .Lc56(%rip), %xmm6
        addsd   %xmm6, %xmm0
        movsd   %xmm2, %xmm6
        mulsd   .Lc16(%rip), %xmm6
        subsd   %xmm6, %xmm0
        movsd   %xmm0, -1376(%rbp)
        /* P3 = (1/3)q0 + (5/6)q1 - (1/6)q2 */
        movsd   %xmm3, %xmm0
        mulsd   .Lc13(%rip), %xmm0
        movsd   %xmm4, %xmm6
        mulsd   .Lc56(%rip), %xmm6
        addsd   %xmm6, %xmm0
        movsd   %xmm5, %xmm6
        mulsd   .Lc16(%rip), %xmm6
        subsd   %xmm6, %xmm0
        movsd   %xmm0, -1368(%rbp)
        /* M1 = -(1/6)q-2 + (5/6)q-1 + (1/3)q0 */
        movsd   %xmm3, %xmm0
        mulsd   .Lc13(%rip), %xmm0
        movsd   %xmm2, %xmm6
        mulsd   .Lc56(%rip), %xmm6
        addsd   %xmm6, %xmm0
        movsd   %xmm1, %xmm6
        mulsd   .Lc16(%rip), %xmm6
        subsd   %xmm6, %xmm0
        movsd   %xmm0, -1360(%rbp)
        /* M2 = (1/3)q-1 + (5/6)q0 - (1/6)q1 */
        movsd   %xmm2, %xmm0
        mulsd   .Lc13(%rip), %xmm0
        movsd   %xmm3, %xmm6
        mulsd   .Lc56(%rip), %xmm6
        addsd   %xmm6, %xmm0
        movsd   %xmm4, %xmm6
        mulsd   .Lc16(%rip), %xmm6
        subsd   %xmm6, %xmm0
        movsd   %xmm0, -1352(%rbp)
        /* M3 = (11/6)q0 - (7/6)q1 + (1/3)q2 */
        movsd   %xmm3, %xmm0
        mulsd   .Lc116(%rip), %xmm0
        movsd   %xmm4, %xmm6
        mulsd   .Lc76(%rip), %xmm6
        subsd   %xmm6, %xmm0
        movsd   %xmm5, %xmm6
        mulsd   .Lc13(%rip), %xmm6
        addsd   %xmm6, %xmm0
        movsd   %xmm0, -1344(%rbp)

        /* beta1 */
        movsd   %xmm1, %xmm0
        subsd   %xmm2, %xmm0
        subsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .Lc1312(%rip), %xmm0
        movsd   %xmm2, %xmm6
        mulsd   .Lfour(%rip), %xmm6
        movsd   %xmm1, %xmm7
        subsd   %xmm6, %xmm7
        movsd   %xmm3, %xmm6
        mulsd   .Lthree(%rip), %xmm6
        addsd   %xmm6, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc14(%rip), %xmm7
        addsd   %xmm7, %xmm0
        movsd   %xmm0, -1336(%rbp)
        /* beta2 */
        movsd   %xmm2, %xmm0
        subsd   %xmm3, %xmm0
        subsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .Lc1312(%rip), %xmm0
        movsd   %xmm2, %xmm7
        subsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc14(%rip), %xmm7
        addsd   %xmm7, %xmm0
        movsd   %xmm0, -1328(%rbp)
        /* beta3 */
        movsd   %xmm3, %xmm0
        subsd   %xmm4, %xmm0
        subsd   %xmm4, %xmm0
        addsd   %xmm5, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .Lc1312(%rip), %xmm0
        movsd   %xmm3, %xmm7
        mulsd   .Lthree(%rip), %xmm7
        movsd   %xmm4, %xmm6
        mulsd   .Lfour(%rip), %xmm6
        subsd   %xmm6, %xmm7
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc14(%rip), %xmm7
        addsd   %xmm7, %xmm0
        movsd   %xmm0, -1320(%rbp)
        /* tau5 = |beta1 - beta3| */
        movsd   -1336(%rbp), %xmm0
        subsd   -1320(%rbp), %xmm0
        andpd   .Labs(%rip), %xmm0
        movsd   %xmm0, -1312(%rbp)

        /* r1,r2,r3 = 1 + tau5/(beta+1e-36) */
        movsd   -1336(%rbp), %xmm0
        addsd   .Ltiny2(%rip), %xmm0
        movsd   -1312(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   .Lone(%rip), %xmm8
        addsd   %xmm1, %xmm8
        movsd   -1328(%rbp), %xmm0
        addsd   .Ltiny2(%rip), %xmm0
        movsd   -1312(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   .Lone(%rip), %xmm9
        addsd   %xmm1, %xmm9
        movsd   -1320(%rbp), %xmm0
        addsd   .Ltiny2(%rip), %xmm0
        movsd   -1312(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   .Lone(%rip), %xmm10
        addsd   %xmm1, %xmm10

        /* s+ = .1 r1 + .6 r2 + .3 r3 ;  s- = .3 r1 + .6 r2 + .1 r3 */
        movsd   %xmm8, %xmm11
        mulsd   .Lg01(%rip), %xmm11
        movsd   %xmm9, %xmm0
        mulsd   .Lg06(%rip), %xmm0
        addsd   %xmm0, %xmm11
        movsd   %xmm10, %xmm0
        mulsd   .Lg03(%rip), %xmm0
        addsd   %xmm0, %xmm11
        movsd   %xmm8, %xmm12
        mulsd   .Lg03(%rip), %xmm12
        movsd   %xmm9, %xmm0
        mulsd   .Lg06(%rip), %xmm0
        addsd   %xmm0, %xmm12
        movsd   %xmm10, %xmm0
        mulsd   .Lg01(%rip), %xmm0
        addsd   %xmm0, %xmm12

        /* q+ = f * ( sum(omega+ P) ) + (1-f) q0 */
        movsd   -1384(%rbp), %xmm0
        mulsd   %xmm8, %xmm0
        mulsd   .Lg01(%rip), %xmm0
        movsd   -1376(%rbp), %xmm1
        mulsd   %xmm9, %xmm1
        mulsd   .Lg06(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   -1368(%rbp), %xmm1
        mulsd   %xmm10, %xmm1
        mulsd   .Lg03(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm11, %xmm0
        movsd   112(%rbx), %xmm2               /* f */
        mulsd   %xmm2, %xmm0
        movsd   .Lone(%rip), %xmm4
        subsd   %xmm2, %xmm4
        mulsd   (%r14), %xmm4
        addsd   %xmm4, %xmm0                   /* q+ */

        /* q- = f * ( sum(omega- M) ) + (1-f) q0 */
        movsd   -1360(%rbp), %xmm3
        mulsd   %xmm8, %xmm3
        mulsd   .Lg03(%rip), %xmm3
        movsd   -1352(%rbp), %xmm4
        mulsd   %xmm9, %xmm4
        mulsd   .Lg06(%rip), %xmm4
        addsd   %xmm4, %xmm3
        movsd   -1344(%rbp), %xmm4
        mulsd   %xmm10, %xmm4
        mulsd   .Lg01(%rip), %xmm4
        addsd   %xmm4, %xmm3
        divsd   %xmm12, %xmm3
        movsd   112(%rbx), %xmm5               /* f */
        mulsd   %xmm5, %xmm3
        movsd   .Lone(%rip), %xmm6
        subsd   %xmm5, %xmm6
        mulsd   (%r14), %xmm6
        addsd   %xmm6, %xmm3                   /* q- */

        /* monotonicity fix */
        movsd   %xmm0, %xmm1
        subsd   (%r14), %xmm1                  /* q+ - q0 */
        movsd   (%r14), %xmm2
        subsd   %xmm3, %xmm2                   /* q0 - q- */
        mulsd   %xmm2, %xmm1
        xorpd   %xmm7, %xmm7
        comisd  %xmm7, %xmm1
        jbe     .Lmono                         /* product <= 0 */
        jmp     .Lvarstore
.Lmono:
        movsd   (%r14), %xmm0
        movsd   %xmm0, %xmm3
.Lvarstore:
        movsd   %xmm0, (%rbx,%r13,8)           /* q+ */
        movsd   %xmm3, 56(%rbx,%r13,8)         /* q- */

        incq    %r13
        cmpq    $7, %r13
        jb      .Lvar

        addq    $128, %rbx
        incq    %rcx
        decl    %edi
        jnz     .Lcell

        /* ---- output pointer of this face ---- */
        movq    -112(%rbp), %r15
        movq    %r12, %rax
        imulq   $40, %rax, %rax
        addq    %rax, %r15

        /* ---- face states V_L = q+_A , V_R = q-_B with floors ---- */
        movsd   -376(%rbp), %xmm0
        maxsd   -88(%rbp), %xmm0
        movsd   %xmm0, -1296(%rbp)             /* rho_L */
        movsd   -368(%rbp), %xmm0
        movsd   %xmm0, -1288(%rbp)             /* u_L */
        movsd   -360(%rbp), %xmm0
        movsd   %xmm0, -1280(%rbp)             /* v_L */
        movsd   -352(%rbp), %xmm0
        movsd   %xmm0, -1272(%rbp)             /* w_L */
        movsd   -344(%rbp), %xmm0
        maxsd   -96(%rbp), %xmm0
        movsd   %xmm0, -1264(%rbp)             /* p_L */
        movsd   -336(%rbp), %xmm0
        movsd   %xmm0, -1256(%rbp)             /* gamma_L */
        movsd   -328(%rbp), %xmm0
        movsd   %xmm0, -1248(%rbp)             /* eps_L */

        movsd   -192(%rbp), %xmm0
        maxsd   -88(%rbp), %xmm0
        movsd   %xmm0, -1240(%rbp)             /* rho_R */
        movsd   -184(%rbp), %xmm0
        movsd   %xmm0, -1232(%rbp)             /* u_R */
        movsd   -176(%rbp), %xmm0
        movsd   %xmm0, -1224(%rbp)             /* v_R */
        movsd   -168(%rbp), %xmm0
        movsd   %xmm0, -1216(%rbp)             /* w_R */
        movsd   -160(%rbp), %xmm0
        maxsd   -96(%rbp), %xmm0
        movsd   %xmm0, -1208(%rbp)             /* p_R */
        movsd   -152(%rbp), %xmm0
        movsd   %xmm0, -1200(%rbp)             /* gamma_R */
        movsd   -144(%rbp), %xmm0
        movsd   %xmm0, -1192(%rbp)             /* eps_R */

        /* ---- zero flux test ---- */
        xorpd   %xmm1, %xmm1
        movsd   -1296(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jbe     .Lchk_pl
        comisd  -80(%rbp), %xmm0
        jb      .Lzeroflux
.Lchk_pl:
        movsd   -1264(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jbe     .Lchk_rr
        comisd  -80(%rbp), %xmm0
        jb      .Lzeroflux
.Lchk_rr:
        movsd   -1240(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jbe     .Lchk_pr
        comisd  -80(%rbp), %xmm0
        jb      .Lzeroflux
.Lchk_pr:
        movsd   -1208(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jbe     .Lnonzero
        comisd  -80(%rbp), %xmm0
        jb      .Lzeroflux

.Lnonzero:
        /* ---- sound speeds and wave speeds ---- */
        movsd   -1256(%rbp), %xmm0
        mulsd   -1264(%rbp), %xmm0
        divsd   -1296(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0                   /* c_L */
        movsd   -1200(%rbp), %xmm1
        mulsd   -1208(%rbp), %xmm1
        divsd   -1240(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1                   /* c_R */
        movsd   -1288(%rbp), %xmm2
        subsd   %xmm0, %xmm2                   /* u_L - c_L */
        movsd   -1232(%rbp), %xmm3
        subsd   %xmm1, %xmm3                   /* u_R - c_R */
        movsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4
        movsd   %xmm4, -1184(%rbp)             /* S_L */
        movsd   -1288(%rbp), %xmm5
        addsd   %xmm0, %xmm5
        movsd   -1232(%rbp), %xmm6
        addsd   %xmm1, %xmm6
        maxsd   %xmm6, %xmm5
        movsd   %xmm5, -1176(%rbp)             /* S_R */

        /* ---- U_s and F_s for both sides ---- */
        xorq    %r9, %r9
.LUF:
        movq    %r9, %rax
        imulq   $56, %rax, %rax
        leaq    -1296(%rbp,%rax), %r10         /* state */
        movsd   (%r10), %xmm0
        movsd   8(%r10), %xmm1
        movsd   16(%r10), %xmm2
        movsd   24(%r10), %xmm3
        movsd   32(%r10), %xmm4
        movsd   48(%r10), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        mulsd   .Lhalf(%rip), %xmm6
        addsd   %xmm5, %xmm6                   /* E_s */
        movq    %r9, %rax
        imulq   $48, %rax, %rax
        leaq    -1168(%rbp,%rax), %r11         /* U_s */
        movsd   %xmm0, (%r11)
        movsd   %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 8(%r11)
        movsd   %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 16(%r11)
        movsd   %xmm0, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 24(%r11)
        movsd   %xmm6, 32(%r11)
        leaq    96(%r11), %r14                 /* F_s */
        movsd   8(%r11), %xmm7
        movsd   %xmm7, (%r14)
        movsd   %xmm7, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   %xmm4, %xmm8
        movsd   %xmm8, 8(%r14)
        movsd   %xmm7, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 16(%r14)
        movsd   %xmm7, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 24(%r14)
        movsd   %xmm6, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 32(%r14)
        incq    %r9
        cmpq    $2, %r9
        jb      .LUF

        /* ---- q* and p* ---- */
        movsd   -1176(%rbp), %xmm0
        subsd   -1232(%rbp), %xmm0             /* S_R - u_R */
        movsd   -1184(%rbp), %xmm1
        subsd   -1288(%rbp), %xmm1             /* S_L - u_L */
        movsd   -1240(%rbp), %xmm2
        mulsd   -1232(%rbp), %xmm2
        movsd   %xmm2, %xmm3
        mulsd   %xmm0, %xmm3                   /* rho_R u_R (S_R-u_R) */
        movsd   -1296(%rbp), %xmm4
        mulsd   -1288(%rbp), %xmm4
        movsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5                   /* rho_L u_L (S_L-u_L) */
        movsd   -1240(%rbp), %xmm6
        mulsd   %xmm0, %xmm6
        movsd   -1296(%rbp), %xmm7
        mulsd   %xmm1, %xmm7
        subsd   %xmm7, %xmm6                   /* den */
        subsd   %xmm5, %xmm3
        addsd   -1264(%rbp), %xmm3
        subsd   -1208(%rbp), %xmm3             /* num */
        divsd   %xmm6, %xmm3
        movsd   %xmm3, -880(%rbp)              /* q* */
        movsd   -880(%rbp), %xmm0
        subsd   -1288(%rbp), %xmm0             /* q* - u_L */
        mulsd   %xmm1, %xmm0
        mulsd   -1296(%rbp), %xmm0
        addsd   -1264(%rbp), %xmm0
        movsd   %xmm0, -872(%rbp)              /* p* */

        /* ---- U*_s ---- */
        xorq    %r9, %r9
.LSTAR:
        movq    %r9, %rax
        imulq   $56, %rax, %rax
        leaq    -1296(%rbp,%rax), %r10
        movq    %r9, %rax
        imulq   $48, %rax, %rax
        leaq    -1168(%rbp,%rax), %r11
        leaq    -976(%rbp,%rax), %r14
        movq    %r9, %rax
        imulq   $8, %rax, %rax
        movsd   -1184(%rbp,%rax), %xmm0        /* S_s */
        movsd   %xmm0, %xmm1
        subsd   8(%r10), %xmm1                 /* N_s */
        movsd   %xmm0, %xmm2
        subsd   -880(%rbp), %xmm2              /* D_s */
        movsd   (%r10), %xmm3
        mulsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3                   /* rho_s N_s / D_s */
        movsd   %xmm3, (%r14)
        movsd   %xmm3, %xmm4
        mulsd   -880(%rbp), %xmm4
        movsd   %xmm4, 8(%r14)
        movsd   %xmm3, %xmm4
        mulsd   16(%r10), %xmm4
        movsd   %xmm4, 16(%r14)
        movsd   %xmm3, %xmm4
        mulsd   24(%r10), %xmm4
        movsd   %xmm4, 24(%r14)
        movsd   32(%r11), %xmm5                /* E_s */
        mulsd   %xmm1, %xmm5
        movsd   -872(%rbp), %xmm6
        mulsd   -880(%rbp), %xmm6
        addsd   %xmm6, %xmm5
        movsd   32(%r10), %xmm6
        mulsd   8(%r10), %xmm6
        subsd   %xmm6, %xmm5
        divsd   %xmm2, %xmm5
        movsd   %xmm5, 32(%r14)
        incq    %r9
        cmpq    $2, %r9
        jb      .LSTAR

        /* ---- flux selection (hybrid ?) ---- */
        movq    -64(%rbp), %rax                /* shock */
        movq    (%rax,%r12,8), %rdx            /* shock[f]   */
        movq    8(%rax,%r12,8), %rcx           /* shock[f+1] */
        orq     %rdx, %rcx
        movq    -72(%rbp), %rdx                /* hybrid */
        testq   %rdx, %rdx
        jz      .Lstd
        testq   %rcx, %rcx
        jz      .Lstd

        /* hybrid HLL */
        xorpd   %xmm1, %xmm1
        movsd   -1184(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        ja      .Luse_FL                       /* S_L > 0 */
        movsd   -1176(%rbp), %xmm2
        comisd  %xmm1, %xmm2
        jb      .Luse_FR                       /* S_L<=0 and S_R<0 */
        /* (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
        movsd   -1176(%rbp), %xmm6
        movsd   -1184(%rbp), %xmm7
        movsd   %xmm6, %xmm8
        subsd   %xmm7, %xmm8
        movsd   %xmm6, %xmm9
        mulsd   %xmm7, %xmm9
        movl    $5, %ecx
        xorq    %rdx, %rdx
.LloopH:
        movsd   -1072(%rbp,%rdx), %xmm0
        mulsd   %xmm6, %xmm0
        movsd   -1024(%rbp,%rdx), %xmm1
        mulsd   %xmm7, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -1120(%rbp,%rdx), %xmm1
        subsd   -1168(%rbp,%rdx), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm8, %xmm0
        movsd   %xmm0, (%r15,%rdx)
        addq    $8, %rdx
        decl    %ecx
        jnz     .LloopH
        jmp     .Lvisc

        /* standard HLLC branch */
.Lstd:
        xorpd   %xmm1, %xmm1
        movsd   -1184(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Luse_FL                       /* S_L >= 0 */
        movsd   -880(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Luse_hllc_L                   /* q* >= 0 */
        movsd   -1176(%rbp), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Luse_hllc_R                   /* S_R >= 0 */
        jmp     .Luse_FR

.Luse_FL:
        movl    $5, %ecx
        xorq    %rdx, %rdx
.LloopFL:
        movsd   -1072(%rbp,%rdx), %xmm0
        movsd   %xmm0, (%r15,%rdx)
        addq    $8, %rdx
        decl    %ecx
        jnz     .LloopFL
        jmp     .Lvisc

.Luse_FR:
        movl    $5, %ecx
        xorq    %rdx, %rdx
.LloopFR:
        movsd   -1024(%rbp,%rdx), %xmm0
        movsd   %xmm0, (%r15,%rdx)
        addq    $8, %rdx
        decl    %ecx
        jnz     .LloopFR
        jmp     .Lvisc

.Luse_hllc_L:
        movsd   -1184(%rbp), %xmm7             /* S_L */
        movl    $5, %ecx
        xorq    %rdx, %rdx
.LloopHL:
        movsd   -976(%rbp,%rdx), %xmm0         /* U*_L */
        subsd   -1168(%rbp,%rdx), %xmm0        /* - U_L */
        mulsd   %xmm7, %xmm0
        addsd   -1072(%rbp,%rdx), %xmm0        /* + F_L */
        movsd   %xmm0, (%r15,%rdx)
        addq    $8, %rdx
        decl    %ecx
        jnz     .LloopHL
        jmp     .Lvisc

.Luse_hllc_R:
        movsd   -1176(%rbp), %xmm7             /* S_R */
        movl    $5, %ecx
        xorq    %rdx, %rdx
.LloopHR:
        movsd   -928(%rbp,%rdx), %xmm0         /* U*_R */
        subsd   -1120(%rbp,%rdx), %xmm0        /* - U_R */
        mulsd   %xmm7, %xmm0
        addsd   -1024(%rbp,%rdx), %xmm0        /* + F_R */
        movsd   %xmm0, (%r15,%rdx)
        addq    $8, %rdx
        decl    %ecx
        jnz     .LloopHR
        jmp     .Lvisc

        /* zero Riemann flux */
.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r15)
        movsd   %xmm0, 8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)

        /* ---------------- artificial viscosity ---------------- */
.Lvisc:
        movq    -56(%rbp), %rax                /* q */
        movq    %r12, %rdx
        addq    $3, %rdx
        imulq   $56, %rdx, %rdx
        leaq    (%rax,%rdx), %r8               /* cell A = f-1 */
        leaq    56(%r8), %r9                   /* cell B = f   */

        /* nu = cvisc * max(u_A - u_B, 0) */
        movsd   8(%r8), %xmm0
        subsd   8(%r9), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   -104(%rbp), %xmm0              /* nu */

        /* W_A = (rho, rho u, rho v, rho w, E^v) */
        movsd   (%r8), %xmm2                   /* rhoA */
        movsd   %xmm2, -1384(%rbp)             /* W_A[0] */
        movsd   8(%r8), %xmm3                  /* uA */
        movsd   %xmm2, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, -1376(%rbp)             /* W_A[1] */
        movsd   16(%r8), %xmm4                 /* vA */
        movsd   %xmm2, %xmm5
        mulsd   %xmm4, %xmm5
        movsd   %xmm5, -1368(%rbp)             /* W_A[2] */
        movsd   24(%r8), %xmm5                 /* wA */
        movsd   %xmm2, %xmm6
        mulsd   %xmm5, %xmm6
        movsd   %xmm6, -1360(%rbp)             /* W_A[3] */
        movsd   %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm4, %xmm8
        mulsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm5, %xmm8
        mulsd   %xmm5, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm2, %xmm7
        mulsd   .Lhalf(%rip), %xmm7
        addsd   48(%r8), %xmm7                 /* + epsA */
        movsd   %xmm7, -1352(%rbp)             /* W_A[4] */

        /* W_B = (rho, rho u, rho v, rho w, E^v) */
        movsd   (%r9), %xmm2                   /* rhoB */
        movsd   %xmm2, -1344(%rbp)             /* W_B[0] */
        movsd   8(%r9), %xmm3                  /* uB */
        movsd   %xmm2, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, -1336(%rbp)             /* W_B[1] */
        movsd   16(%r9), %xmm4                 /* vB */
        movsd   %xmm2, %xmm5
        mulsd   %xmm4, %xmm5
        movsd   %xmm5, -1328(%rbp)             /* W_B[2] */
        movsd   24(%r9), %xmm5                 /* wB */
        movsd   %xmm2, %xmm6
        mulsd   %xmm5, %xmm6
        movsd   %xmm6, -1320(%rbp)             /* W_B[3] */
        movsd   %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm4, %xmm8
        mulsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm5, %xmm8
        mulsd   %xmm5, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm2, %xmm7
        mulsd   .Lhalf(%rip), %xmm7
        addsd   48(%r9), %xmm7                 /* + epsB */
        movsd   %xmm7, -1312(%rbp)             /* W_B[4] */

        /* flux[i] += nu * (W_A[i] - W_B[i]) */
        movl    $5, %ecx
        xorq    %rdx, %rdx
.Lviscloop:
        movsd   -1384(%rbp,%rdx), %xmm1
        subsd   -1344(%rbp,%rdx), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   (%r15,%rdx), %xmm2
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%r15,%rdx)
        addq    $8, %rdx
        decl    %ecx
        jnz     .Lviscloop

        incq    %r12
        movq    -48(%rbp), %rax
        cmpq    %rax, %r12
        jbe     .Lface

        addq    $1344, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align 16
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lone:          .double 1.0
.Lhalf:         .double 0.5
.Lc14:          .double 0.25
.Lthree:        .double 3.0
.Lfour:         .double 4.0
.Lc13:          .double 0.33333333333333333333333333333333
.Lc76:          .double 1.1666666666666666666666666666667
.Lc116:         .double 1.8333333333333333333333333333333
.Lc16:          .double 0.1666666666666666666666666666667
.Lc56:          .double 0.8333333333333333333333333333333
.Lc1312:        .double 1.0833333333333333333333333333333
.Lc085:         .double 0.85
.Lc075:         .double 0.75
.Lc01:          .double 0.1
.Lg01:          .double 0.1
.Lg06:          .double 0.6
.Lg03:          .double 0.3
.Leta:          .double 1e-99
.Ltiny2:        .double 1e-36

        .section .note.GNU-stack,"",@progbits
