/* ------------------------------------------------------------------
 *  ni_faceflux
 *
 *  void ni_faceflux(long n, const double *q, const long *shock,
 *                   long hybrid, double tiny, double smalldens,
 *                   double smallpres, double cvisc, double *flux);
 *
 *  x86-64 System V AMD64 ABI, GNU assembler, AT&T syntax.
 *  No external calls, SSE2 scalar arithmetic.
 *
 *  stack frame (576 bytes):
 *      0   tiny       8   smalldens   16  smallpres   24  cvisc
 *     32   n         40   hybrid      48  flattening coefficient
 *     64   prevR[7] 128   curR[7]    184  curL[7]
 *    240   side A (U[5], u, p, c)   304  side B (U[5], u, p, c)
 *    368   SL  376  SR  384  qs  392  ps  400  S
 *    416   FL[5]   456  FR[5]   496  star[5]
 *
 *  r12 = q, r13 = shock, r14 = flux, r15 = cell index c (= face f),
 *  rbx = &q[7*(c+3)]
 * ------------------------------------------------------------------ */

        .text
        .p2align 4
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $576, %rsp

        movsd   %xmm0, 0(%rsp)          /* tiny      */
        movsd   %xmm1, 8(%rsp)          /* smalldens */
        movsd   %xmm2, 16(%rsp)         /* smallpres */
        movsd   %xmm3, 24(%rsp)         /* cvisc     */
        movq    %rdi, 32(%rsp)          /* n         */
        movq    %rcx, 40(%rsp)          /* hybrid    */
        movq    %rsi, %r12              /* q         */
        movq    %rdx, %r13              /* shock     */
        movq    %r8,  %r14              /* flux      */

        leaq    112(%r12), %rbx         /* &cell -1  */
        movq    $-1, %r15               /* c = -1    */

/* ================== loop over cells -1 .. n ================== */
.Lcell:

        /* ------------- 1. flattening coefficient ------------- */
        movsd   88(%rbx), %xmm5         /* p(c+1) */
        subsd   -24(%rbx), %xmm5        /* p(c-1) */
        andpd   .Lc_abs(%rip), %xmm5    /* d      */
        movsd   144(%rbx), %xmm1        /* p(c+2) */
        subsd   -80(%rbx), %xmm1        /* p(c-2) */
        andpd   .Lc_abs(%rip), %xmm1
        maxsd   .Lc_1em99(%rip), %xmm1
        movsd   %xmm5, %xmm6
        divsd   %xmm1, %xmm6            /* b */
        movsd   40(%rbx), %xmm7         /* gamma(c) */
        mulsd   32(%rbx), %xmm7         /* gamma * p(c) */
        movsd   %xmm5, %xmm8
        divsd   %xmm7, %xmm8            /* z */
        movsd   64(%rbx), %xmm0         /* u(c+1) */
        comisd  8(%rbx), %xmm0          /* u(c)   */
        jae     .Lcoef_one
        movsd   .Lc_085(%rip), %xmm0
        subsd   %xmm6, %xmm0
        divsd   .Lc_010(%rip), %xmm0
        maxsd   .Lc_zero(%rip), %xmm0
        minsd   .Lc_one(%rip), %xmm0
        movsd   .Lc_075(%rip), %xmm1
        subsd   %xmm8, %xmm1
        divsd   .Lc_050(%rip), %xmm1
        minsd   .Lc_one(%rip), %xmm1
        maxsd   %xmm1, %xmm0
        minsd   .Lc_one(%rip), %xmm0
        jmp     .Lcoef_st
.Lcoef_one:
        movsd   .Lc_one(%rip), %xmm0
.Lcoef_st:
        movsd   %xmm0, 48(%rsp)

        /* ------- 2. WENO5 reconstruction, 7 variables ------- */
        xorl    %ecx, %ecx
        movq    %rbx, %rax
.Lvar:
        movsd   -112(%rax), %xmm0       /* s0 */
        movsd   -56(%rax), %xmm1        /* s1 */
        movsd   0(%rax), %xmm2          /* s2 */
        movsd   56(%rax), %xmm3         /* s3 */
        movsd   112(%rax), %xmm4        /* s4 */

        /* b1 */
        movsd   %xmm1, %xmm5
        mulsd   .Lc_2(%rip), %xmm5
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc_1312(%rip), %xmm6
        movsd   %xmm1, %xmm5
        mulsd   .Lc_4(%rip), %xmm5
        movsd   %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movsd   %xmm2, %xmm5
        mulsd   .Lc_3(%rip), %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc_025(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, %xmm13

        /* b2 */
        movsd   %xmm2, %xmm5
        mulsd   .Lc_2(%rip), %xmm5
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc_1312(%rip), %xmm6
        movsd   %xmm1, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc_025(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, %xmm14

        /* b3 */
        movsd   %xmm3, %xmm5
        mulsd   .Lc_2(%rip), %xmm5
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc_1312(%rip), %xmm6
        movsd   %xmm3, %xmm5
        mulsd   .Lc_4(%rip), %xmm5
        movsd   %xmm2, %xmm7
        mulsd   .Lc_3(%rip), %xmm7
        subsd   %xmm5, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc_025(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, %xmm15

        /* tau and c1,c2,c3 */
        movsd   %xmm13, %xmm8
        subsd   %xmm15, %xmm8
        andpd   .Lc_abs(%rip), %xmm8    /* tau */
        movsd   %xmm13, %xmm5
        addsd   .Lc_e36(%rip), %xmm5
        movsd   %xmm8, %xmm10
        divsd   %xmm5, %xmm10
        addsd   .Lc_one(%rip), %xmm10   /* c1 */
        movsd   %xmm14, %xmm5
        addsd   .Lc_e36(%rip), %xmm5
        movsd   %xmm8, %xmm11
        divsd   %xmm5, %xmm11
        addsd   .Lc_one(%rip), %xmm11   /* c2 */
        movsd   %xmm15, %xmm5
        addsd   .Lc_e36(%rip), %xmm5
        movsd   %xmm8, %xmm12
        divsd   %xmm5, %xmm12
        addsd   .Lc_one(%rip), %xmm12   /* c3 */

        /* right-face stencils */
        movsd   %xmm0, %xmm13
        mulsd   .Lc_2(%rip), %xmm13
        movsd   %xmm1, %xmm5
        mulsd   .Lc_7(%rip), %xmm5
        subsd   %xmm5, %xmm13
        movsd   %xmm2, %xmm5
        mulsd   .Lc_11(%rip), %xmm5
        addsd   %xmm5, %xmm13
        divsd   .Lc_6(%rip), %xmm13

        xorpd   %xmm14, %xmm14
        subsd   %xmm1, %xmm14
        movsd   %xmm2, %xmm5
        mulsd   .Lc_5(%rip), %xmm5
        addsd   %xmm5, %xmm14
        movsd   %xmm3, %xmm5
        mulsd   .Lc_2(%rip), %xmm5
        addsd   %xmm5, %xmm14
        divsd   .Lc_6(%rip), %xmm14

        movsd   %xmm2, %xmm15
        mulsd   .Lc_2(%rip), %xmm15
        movsd   %xmm3, %xmm5
        mulsd   .Lc_5(%rip), %xmm5
        addsd   %xmm5, %xmm15
        subsd   %xmm4, %xmm15
        divsd   .Lc_6(%rip), %xmm15

        /* right value, weights 0.1c1, 0.6c2, 0.3c3 */
        movsd   .Lc_01(%rip), %xmm5
        mulsd   %xmm10, %xmm5
        movsd   .Lc_06(%rip), %xmm6
        mulsd   %xmm11, %xmm6
        movsd   .Lc_03(%rip), %xmm7
        mulsd   %xmm12, %xmm7
        movsd   %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        mulsd   %xmm13, %xmm5
        mulsd   %xmm14, %xmm6
        mulsd   %xmm15, %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        divsd   %xmm8, %xmm5            /* R in xmm5 */

        /* left-face stencils */
        xorpd   %xmm13, %xmm13
        subsd   %xmm0, %xmm13
        movsd   %xmm1, %xmm7
        mulsd   .Lc_5(%rip), %xmm7
        addsd   %xmm7, %xmm13
        movsd   %xmm2, %xmm7
        mulsd   .Lc_2(%rip), %xmm7
        addsd   %xmm7, %xmm13
        divsd   .Lc_6(%rip), %xmm13

        movsd   %xmm1, %xmm14
        mulsd   .Lc_2(%rip), %xmm14
        movsd   %xmm2, %xmm7
        mulsd   .Lc_5(%rip), %xmm7
        addsd   %xmm7, %xmm14
        subsd   %xmm3, %xmm14
        divsd   .Lc_6(%rip), %xmm14

        movsd   %xmm2, %xmm15
        mulsd   .Lc_11(%rip), %xmm15
        movsd   %xmm3, %xmm7
        mulsd   .Lc_7(%rip), %xmm7
        subsd   %xmm7, %xmm15
        movsd   %xmm4, %xmm7
        mulsd   .Lc_2(%rip), %xmm7
        addsd   %xmm7, %xmm15
        divsd   .Lc_6(%rip), %xmm15

        /* left value, weights 0.3c1, 0.6c2, 0.1c3 */
        movsd   .Lc_03(%rip), %xmm6
        mulsd   %xmm10, %xmm6
        movsd   .Lc_06(%rip), %xmm7
        mulsd   %xmm11, %xmm7
        movsd   .Lc_01(%rip), %xmm8
        mulsd   %xmm12, %xmm8
        movsd   %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        addsd   %xmm8, %xmm9
        mulsd   %xmm13, %xmm6
        mulsd   %xmm14, %xmm7
        mulsd   %xmm15, %xmm8
        addsd   %xmm7, %xmm6
        addsd   %xmm8, %xmm6
        divsd   %xmm9, %xmm6            /* L in xmm6 */

        /* mixing with the cell value */
        movsd   48(%rsp), %xmm7         /* coefficient */
        movsd   .Lc_one(%rip), %xmm8
        subsd   %xmm7, %xmm8            /* 1 - coefficient */
        movsd   %xmm5, %xmm9
        mulsd   %xmm7, %xmm9
        movsd   %xmm2, %xmm10
        mulsd   %xmm8, %xmm10
        addsd   %xmm10, %xmm9           /* mixed R */
        movsd   %xmm6, %xmm10
        mulsd   %xmm7, %xmm10
        movsd   %xmm2, %xmm11
        mulsd   %xmm8, %xmm11
        addsd   %xmm11, %xmm10          /* mixed L */

        /* monotonicity fix */
        movsd   %xmm9, %xmm11
        subsd   %xmm2, %xmm11           /* R - s2 */
        movsd   %xmm2, %xmm12
        subsd   %xmm10, %xmm12          /* s2 - L */
        mulsd   %xmm12, %xmm11
        ucomisd .Lc_zero(%rip), %xmm11
        ja      .Lmono_ok
        movsd   %xmm2, %xmm9
        movsd   %xmm2, %xmm10
.Lmono_ok:
        /* density / pressure floors */
        testl   %ecx, %ecx
        jne     .Lchk_p
        maxsd   8(%rsp), %xmm9
        maxsd   8(%rsp), %xmm10
        jmp     .Lvar_st
.Lchk_p:
        cmpl    $4, %ecx
        jne     .Lvar_st
        maxsd   16(%rsp), %xmm9
        maxsd   16(%rsp), %xmm10
.Lvar_st:
        movsd   %xmm9, 128(%rsp,%rcx,8)     /* curR[v] */
        movsd   %xmm10, 184(%rsp,%rcx,8)    /* curL[v] */
        addq    $8, %rax
        incl    %ecx
        cmpl    $7, %ecx
        jb      .Lvar

        /* ------------- 3. Riemann solver (face f) ------------- */
        testq   %r15, %r15
        js      .Lcopy_R                /* c = -1 : no face */

        leaq    (%r15,%r15,4), %rax     /* 5*f        */
        leaq    (%r14,%rax,8), %rdi     /* &flux[5*f] */

        /* floor test */
        movsd   64(%rsp), %xmm0
        minsd   184(%rsp), %xmm0
        minsd   96(%rsp), %xmm0
        minsd   216(%rsp), %xmm0
        comisd  0(%rsp), %xmm0
        jb      .Lzero_flux

        /* ---- side A : left state (prevR) ---- */
        movsd   64(%rsp), %xmm0         /* rho */
        movsd   72(%rsp), %xmm1         /* u   */
        movsd   80(%rsp), %xmm2         /* v   */
        movsd   88(%rsp), %xmm3         /* w   */
        movsd   96(%rsp), %xmm4         /* p   */
        movsd   104(%rsp), %xmm5        /* gam */
        movsd   112(%rsp), %xmm6        /* en  */
        movsd   %xmm0, 240(%rsp)        /* U0 */
        movsd   %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 248(%rsp)        /* U1 */
        movsd   %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 256(%rsp)        /* U2 */
        movsd   %xmm0, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 264(%rsp)        /* U3 */
        movsd   %xmm1, %xmm7
        mulsd   %xmm7, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   .Lc_half(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, 272(%rsp)        /* U4 */
        movsd   %xmm1, 280(%rsp)        /* u */
        movsd   %xmm4, 288(%rsp)        /* p */
        movsd   %xmm5, %xmm9
        mulsd   %xmm4, %xmm9
        divsd   %xmm0, %xmm9
        sqrtsd  %xmm9, %xmm9
        movsd   %xmm9, 296(%rsp)        /* sound speed */

        /* ---- side B : right state (curL) ---- */
        movsd   184(%rsp), %xmm0        /* rho */
        movsd   192(%rsp), %xmm1        /* u   */
        movsd   200(%rsp), %xmm2        /* v   */
        movsd   208(%rsp), %xmm3        /* w   */
        movsd   216(%rsp), %xmm4        /* p   */
        movsd   224(%rsp), %xmm5        /* gam */
        movsd   232(%rsp), %xmm6        /* en  */
        movsd   %xmm0, 304(%rsp)        /* U0 */
        movsd   %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 312(%rsp)        /* U1 */
        movsd   %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 320(%rsp)        /* U2 */
        movsd   %xmm0, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 328(%rsp)        /* U3 */
        movsd   %xmm1, %xmm7
        mulsd   %xmm7, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   .Lc_half(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        addsd   %xmm6, %xmm7
        movsd   %xmm7, 336(%rsp)        /* U4 */
        movsd   %xmm1, 344(%rsp)        /* u */
        movsd   %xmm4, 352(%rsp)        /* p */
        movsd   %xmm5, %xmm9
        mulsd   %xmm4, %xmm9
        divsd   %xmm0, %xmm9
        sqrtsd  %xmm9, %xmm9
        movsd   %xmm9, 360(%rsp)        /* sound speed */

        /* Davis wave speeds */
        movsd   280(%rsp), %xmm0
        subsd   296(%rsp), %xmm0
        movsd   344(%rsp), %xmm1
        subsd   360(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 368(%rsp)        /* SL */
        movsd   280(%rsp), %xmm0
        addsd   296(%rsp), %xmm0
        movsd   344(%rsp), %xmm1
        addsd   360(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 376(%rsp)        /* SR */

        /* physical flux of side A */
        movsd   280(%rsp), %xmm0        /* u  */
        movsd   248(%rsp), %xmm1        /* U1 */
        movsd   %xmm1, 416(%rsp)        /* F0 */
        movsd   %xmm1, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   288(%rsp), %xmm2
        movsd   %xmm2, 424(%rsp)        /* F1 */
        movsd   256(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 432(%rsp)        /* F2 */
        movsd   264(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 440(%rsp)        /* F3 */
        movsd   272(%rsp), %xmm2
        addsd   288(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 448(%rsp)        /* F4 */

        /* physical flux of side B */
        movsd   344(%rsp), %xmm0        /* u  */
        movsd   312(%rsp), %xmm1        /* U1 */
        movsd   %xmm1, 456(%rsp)        /* F0 */
        movsd   %xmm1, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   352(%rsp), %xmm2
        movsd   %xmm2, 464(%rsp)        /* F1 */
        movsd   320(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 472(%rsp)        /* F2 */
        movsd   328(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 480(%rsp)        /* F3 */
        movsd   336(%rsp), %xmm2
        addsd   352(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 488(%rsp)        /* F4 */

        /* scheme selection */
        cmpq    $0, 40(%rsp)            /* hybrid ? */
        je      .Lstd_choice
        leaq    (%r13,%r15,8), %rax     /* &shock[f] */
        movq    (%rax), %rcx            /* shock[f]   */
        orq     8(%rax), %rcx           /* shock[f+1] */
        jne     .Lshock_choice
.Lstd_choice:
        movsd   368(%rsp), %xmm0
        comisd  .Lc_zero(%rip), %xmm0
        jae     .Lcopy_A                /* SL >= 0 */
        movsd   376(%rsp), %xmm0
        comisd  .Lc_zero(%rip), %xmm0
        jb      .Lcopy_B                /* SR <  0 */
        jmp     .Lhllc

.Lshock_choice:
        movsd   368(%rsp), %xmm0
        comisd  .Lc_zero(%rip), %xmm0
        ja      .Lcopy_A                /* SL >  0 */
        movsd   376(%rsp), %xmm0
        comisd  .Lc_zero(%rip), %xmm0
        jb      .Lcopy_B                /* SR <  0 */
        jmp     .Lhll

.Lcopy_A:
        movsd   416(%rsp), %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   424(%rsp), %xmm0
        movsd   %xmm0, 8(%rdi)
        movsd   432(%rsp), %xmm0
        movsd   %xmm0, 16(%rdi)
        movsd   440(%rsp), %xmm0
        movsd   %xmm0, 24(%rdi)
        movsd   448(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)
        jmp     .Lvisc

.Lcopy_B:
        movsd   456(%rsp), %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   464(%rsp), %xmm0
        movsd   %xmm0, 8(%rdi)
        movsd   472(%rsp), %xmm0
        movsd   %xmm0, 16(%rdi)
        movsd   480(%rsp), %xmm0
        movsd   %xmm0, 24(%rdi)
        movsd   488(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)
        jmp     .Lvisc

.Lzero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   %xmm0, 8(%rdi)
        movsd   %xmm0, 16(%rdi)
        movsd   %xmm0, 24(%rdi)
        movsd   %xmm0, 32(%rdi)
        jmp     .Lvisc

/* ------------------------------- HLL ------------------------------- */
.Lhll:
        movsd   376(%rsp), %xmm8        /* SR */
        movsd   368(%rsp), %xmm7        /* SL */
        movsd   %xmm8, %xmm9
        subsd   %xmm7, %xmm9            /* SR - SL */
        movsd   %xmm8, %xmm10
        mulsd   %xmm7, %xmm10           /* SR * SL */
        xorl    %ecx, %ecx
.Lhll_loop:
        movsd   416(%rsp,%rcx,8), %xmm0
        mulsd   %xmm8, %xmm0            /* SR * FL */
        movsd   456(%rsp,%rcx,8), %xmm1
        mulsd   %xmm7, %xmm1            /* SL * FR */
        subsd   %xmm1, %xmm0
        movsd   304(%rsp,%rcx,8), %xmm1
        subsd   240(%rsp,%rcx,8), %xmm1 /* UR - UL */
        mulsd   %xmm10, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 0(%rdi,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jb      .Lhll_loop
        jmp     .Lvisc

/* ------------------------------ HLLC ------------------------------ */
.Lhllc:
        movsd   368(%rsp), %xmm0
        subsd   280(%rsp), %xmm0        /* SL - uL */
        mulsd   240(%rsp), %xmm0        /* mL      */
        movsd   376(%rsp), %xmm1
        subsd   344(%rsp), %xmm1        /* SR - uR */
        mulsd   304(%rsp), %xmm1        /* mR      */

        movsd   %xmm1, %xmm2
        mulsd   344(%rsp), %xmm2        /* mR*uR */
        movsd   %xmm0, %xmm3
        mulsd   280(%rsp), %xmm3        /* mL*uL */
        subsd   %xmm3, %xmm2
        addsd   288(%rsp), %xmm2        /* + pL  */
        subsd   352(%rsp), %xmm2        /* - pR  */
        movsd   %xmm1, %xmm3
        subsd   %xmm0, %xmm3            /* mR - mL */
        divsd   %xmm3, %xmm2            /* qs */
        movsd   %xmm2, 384(%rsp)

        movsd   %xmm2, %xmm3
        subsd   280(%rsp), %xmm3        /* qs - uL */
        mulsd   %xmm0, %xmm3            /* * mL    */
        addsd   288(%rsp), %xmm3        /* + pL    */
        movsd   %xmm3, 392(%rsp)        /* ps */

        comisd  .Lc_zero(%rip), %xmm2
        jae     .Lhllc_left
.Lhllc_right:
        leaq    304(%rsp), %rbp
        movsd   376(%rsp), %xmm0        /* S = SR */
        leaq    456(%rsp), %rdx         /* FR */
        jmp     .Lhllc_star
.Lhllc_left:
        leaq    240(%rsp), %rbp
        movsd   368(%rsp), %xmm0        /* S = SL */
        leaq    416(%rsp), %rdx         /* FL */
.Lhllc_star:
        movsd   %xmm0, 400(%rsp)        /* S */
        subsd   40(%rbp), %xmm0         /* k = S - u */
        movsd   400(%rsp), %xmm1
        subsd   384(%rsp), %xmm1        /* d = S - qs */
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* kd = k/d */

        movsd   0(%rbp), %xmm3          /* rho */
        mulsd   %xmm2, %xmm3            /* star0 = rho * kd */
        movsd   %xmm3, 496(%rsp)
        movsd   %xmm3, %xmm4
        mulsd   384(%rsp), %xmm4        /* star1 = star0 * qs */
        movsd   %xmm4, 504(%rsp)
        movsd   16(%rbp), %xmm5         /* U2 = rho*v */
        mulsd   %xmm2, %xmm5            /* star2 = U2 * kd */
        movsd   %xmm5, 512(%rsp)
        movsd   24(%rbp), %xmm6         /* U3 = rho*w */
        mulsd   %xmm2, %xmm6            /* star3 = U3 * kd */
        movsd   %xmm6, 520(%rsp)
        movsd   32(%rbp), %xmm7         /* E */
        mulsd   %xmm0, %xmm7            /* E*k */
        movsd   392(%rsp), %xmm8        /* ps */
        mulsd   384(%rsp), %xmm8        /* ps*qs */
        addsd   %xmm8, %xmm7
        movsd   48(%rbp), %xmm8         /* p */
        mulsd   40(%rbp), %xmm8         /* p*u */
        subsd   %xmm8, %xmm7
        divsd   %xmm1, %xmm7            /* star4 */
        movsd   %xmm7, 528(%rsp)

        xorl    %ecx, %ecx
.Lhllc_loop:
        movsd   496(%rsp,%rcx,8), %xmm0
        subsd   0(%rbp,%rcx,8), %xmm0   /* star - U */
        mulsd   400(%rsp), %xmm0        /* * S */
        addsd   0(%rdx,%rcx,8), %xmm0   /* + F */
        movsd   %xmm0, 0(%rdi,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jb      .Lhllc_loop
        jmp     .Lvisc

/* ------------------- 4. artificial viscosity ------------------- */
.Lvisc:
        movsd   24(%rsp), %xmm0
        ucomisd .Lc_zero(%rip), %xmm0
        je      .Lcopy_R

        movsd   -48(%rbx), %xmm1        /* u of cell f-1 */
        subsd   8(%rbx), %xmm1          /* u of cell f   */
        maxsd   .Lc_zero(%rip), %xmm1
        mulsd   24(%rsp), %xmm1         /* nu */

        /* mass */
        movsd   -56(%rbx), %xmm2
        subsd   0(%rbx), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   0(%rdi), %xmm2
        movsd   %xmm2, 0(%rdi)
        /* x-momentum */
        movsd   -56(%rbx), %xmm2
        mulsd   -48(%rbx), %xmm2
        movsd   0(%rbx), %xmm3
        mulsd   8(%rbx), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        addsd   8(%rdi), %xmm2
        movsd   %xmm2, 8(%rdi)
        /* y-momentum */
        movsd   -56(%rbx), %xmm2
        mulsd   -40(%rbx), %xmm2
        movsd   0(%rbx), %xmm3
        mulsd   16(%rbx), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        addsd   16(%rdi), %xmm2
        movsd   %xmm2, 16(%rdi)
        /* z-momentum */
        movsd   -56(%rbx), %xmm2
        mulsd   -32(%rbx), %xmm2
        movsd   0(%rbx), %xmm3
        mulsd   24(%rbx), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        addsd   24(%rdi), %xmm2
        movsd   %xmm2, 24(%rdi)
        /* energy */
        movsd   -48(%rbx), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   -40(%rbx), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   -32(%rbx), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   -56(%rbx), %xmm2
        movsd   8(%rbx), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%rbx), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%rbx), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        mulsd   0(%rbx), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   .Lc_half(%rip), %xmm2
        movsd   -8(%rbx), %xmm4
        subsd   48(%rbx), %xmm4
        addsd   %xmm4, %xmm2
        mulsd   %xmm1, %xmm2
        addsd   32(%rdi), %xmm2
        movsd   %xmm2, 32(%rdi)

        jmp     .Lcopy_R

/* ---------- shift right state for the next face ---------- */
.Lcopy_R:
        movsd   128(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp)
        movsd   136(%rsp), %xmm0
        movsd   %xmm0, 72(%rsp)
        movsd   144(%rsp), %xmm0
        movsd   %xmm0, 80(%rsp)
        movsd   152(%rsp), %xmm0
        movsd   %xmm0, 88(%rsp)
        movsd   160(%rsp), %xmm0
        movsd   %xmm0, 96(%rsp)
        movsd   168(%rsp), %xmm0
        movsd   %xmm0, 104(%rsp)
        movsd   176(%rsp), %xmm0
        movsd   %xmm0, 112(%rsp)

        addq    $56, %rbx
        incq    %r15
        cmpq    32(%rsp), %r15
        jle     .Lcell

        /* ------------------------ done ------------------------ */
        addq    $576, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

/* --------------------------- constants --------------------------- */
        .section .rodata
        .balign 16
.Lc_abs:        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lc_zero:       .double 0.0
.Lc_one:        .double 1.0
.Lc_half:       .double 0.5
.Lc_025:        .double 0.25
.Lc_01:         .double 0.1
.Lc_03:         .double 0.3
.Lc_06:         .double 0.6
.Lc_010:        .double 0.10
.Lc_050:        .double 0.50
.Lc_075:        .double 0.75
.Lc_085:        .double 0.85
.Lc_1em99:      .double 1e-99
.Lc_e36:        .double 1e-36
.Lc_1312:       .double 1.0833333333333333
.Lc_2:          .double 2.0
.Lc_3:          .double 3.0
.Lc_4:          .double 4.0
.Lc_5:          .double 5.0
.Lc_6:          .double 6.0
.Lc_7:          .double 7.0
.Lc_11:         .double 11.0

        .section .note.GNU-stack,"",@progbits
