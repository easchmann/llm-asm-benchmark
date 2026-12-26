/* spark_faceflux(n, q, shock, hybrid, tiny, smalldens, smallpres, cvisc, flux)
 *
 * Stack frame (relative to %rsp):
 *    0   Rbuf0[7]      right-face states (buffer A)
 *   56   Rbuf1[7]      right-face states (buffer B)
 *  112   Lcur[7]       left-face states of the current cell
 *  168   tiny
 *  176   smalldens
 *  184   smallpres
 *  192   cvisc
 *  200   hybrid
 *  208   UL[5]         248 FL[5]      288 UR[5]     328 FR[5]   368 US[5]
 *  408   cL   416 cR   424 qs  432 ps  440 S  448 r  456 (S-qs)
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $480, %rsp

        movsd   %xmm0, 168(%rsp)          /* tiny       */
        movsd   %xmm1, 176(%rsp)          /* smalldens  */
        movsd   %xmm2, 184(%rsp)          /* smallpres  */
        movsd   %xmm3, 192(%rsp)          /* cvisc      */
        movq    %rcx, 200(%rsp)           /* hybrid     */
        movq    %rdi, %r15                /* n          */
        movq    %rsi, %r13                /* q          */
        movq    %rdx, %r14                /* shock      */
        movq    %r8,  %rbx                /* flux       */

        movq    %rsp, %r10                /* right state buffer to fill      */
        leaq    56(%rsp), %r11            /* right state buffer of cell c-1  */
        leaq    56(%r13), %rbp            /* &q[c-2][0], c = -1              */
        movq    $-1, %r12                 /* c = -1 .. n                     */

.Lloop:
        /* ---------- 1. flattening coefficient ---------- */
        movsd   .LC_one(%rip), %xmm15     /* running minimum = 1             */
        leaq    56(%rbp), %rax            /* &q[j][0], j = c-1               */
        movq    $3, %rcx
.Lflat:
        movsd   88(%rax), %xmm7           /* p[j+1]                          */
        subsd   -24(%rax), %xmm7          /* - p[j-1]                        */
        andpd   .LC_abs(%rip), %xmm7      /* d                               */
        movsd   144(%rax), %xmm8          /* p[j+2]                          */
        subsd   -80(%rax), %xmm8          /* - p[j-2]                        */
        andpd   .LC_abs(%rip), %xmm8
        maxsd   .LC_1e99(%rip), %xmm8     /* denominator >= 1e-99            */
        movapd  %xmm7, %xmm10
        divsd   %xmm8, %xmm10             /* beta                            */
        movsd   40(%rax), %xmm11          /* gamma[j]                        */
        mulsd   32(%rax), %xmm11          /* * p[j]                          */
        movapd  %xmm7, %xmm12
        divsd   %xmm11, %xmm12            /* z                               */
        movsd   64(%rax), %xmm13          /* u[j+1]                          */
        movsd   -48(%rax), %xmm14         /* u[j-1]                          */
        ucomisd %xmm14, %xmm13
        jae     .Lflat1                   /* u[j+1] >= u[j-1] -> value 1     */
        movsd   .LC_085(%rip), %xmm7
        subsd   %xmm10, %xmm7
        divsd   .LC_01(%rip), %xmm7       /* (0.85-beta)/(0.85-0.75)         */
        xorps   %xmm8, %xmm8
        maxsd   %xmm8, %xmm7
        movsd   .LC_one(%rip), %xmm8
        minsd   %xmm8, %xmm7              /* clamped to 0..1                 */
        movsd   .LC_075(%rip), %xmm9
        subsd   %xmm12, %xmm9
        divsd   .LC_half(%rip), %xmm9     /* (0.75-z)/(0.75-0.25)            */
        minsd   %xmm8, %xmm9              /* capped at 1                     */
        maxsd   %xmm9, %xmm7              /* larger of the two               */
        jmp     .LflatT
.Lflat1:
        movsd   .LC_one(%rip), %xmm7
.LflatT:
        minsd   %xmm7, %xmm15
        addq    $56, %rax
        decq    %rcx
        jnz     .Lflat
        /* xmm15 = flattening coefficient of cell c */

        /* ---------- 2. WENO5 reconstruction ---------- */
        xorq    %rcx, %rcx                /* v = 0 .. 6                      */
.Lrec:
        movsd   (%rbp,%rcx,8), %xmm0      /* s0 */
        movsd   56(%rbp,%rcx,8), %xmm1    /* s1 */
        movsd   112(%rbp,%rcx,8), %xmm2   /* s2 */
        movsd   168(%rbp,%rcx,8), %xmm3   /* s3 */
        movsd   224(%rbp,%rcx,8), %xmm4   /* s4 */

        /* t1 = s0 - 2 s1 + s2 */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        /* t1b = s0 - 4 s1 + 3 s2 */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm0, %xmm8
        subsd   %xmm5, %xmm8
        movapd  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm8
        /* b1 */
        movapd  %xmm6, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .LC_1312(%rip), %xmm10
        movapd  %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC_quarter(%rip), %xmm9
        addsd   %xmm9, %xmm10

        /* t2 = s1 - 2 s2 + s3 */
        movapd  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        /* t2b = s1 - s3 */
        movapd  %xmm1, %xmm8
        subsd   %xmm3, %xmm8
        /* b2 */
        movapd  %xmm6, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   .LC_1312(%rip), %xmm11
        movapd  %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC_quarter(%rip), %xmm9
        addsd   %xmm9, %xmm11

        /* t3 = s2 - 2 s3 + s4 */
        movapd  %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        /* t3b = 3 s2 - 4 s3 + s4 */
        movapd  %xmm2, %xmm8
        addsd   %xmm8, %xmm8
        addsd   %xmm2, %xmm8
        movapd  %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm5
        subsd   %xmm5, %xmm8
        addsd   %xmm4, %xmm8
        /* b3 */
        movapd  %xmm6, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   .LC_1312(%rip), %xmm12
        movapd  %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC_quarter(%rip), %xmm9
        addsd   %xmm9, %xmm12

        /* tau = |b1 - b3| */
        movapd  %xmm10, %xmm13
        subsd   %xmm12, %xmm13
        andpd   .LC_abs(%rip), %xmm13
        /* c1 */
        movapd  %xmm10, %xmm5
        addsd   .LC_1e36(%rip), %xmm5
        movapd  %xmm13, %xmm6
        divsd   %xmm5, %xmm6
        addsd   .LC_one(%rip), %xmm6
        /* c2 */
        movapd  %xmm11, %xmm5
        addsd   .LC_1e36(%rip), %xmm5
        movapd  %xmm13, %xmm7
        divsd   %xmm5, %xmm7
        addsd   .LC_one(%rip), %xmm7
        /* c3 */
        movapd  %xmm12, %xmm5
        addsd   .LC_1e36(%rip), %xmm5
        movapd  %xmm13, %xmm8
        divsd   %xmm5, %xmm8
        addsd   .LC_one(%rip), %xmm8

        /* candidate polynomials for the right face */
        movsd   .LC_2(%rip), %xmm9
        mulsd   %xmm0, %xmm9
        movsd   .LC_7(%rip), %xmm10
        mulsd   %xmm1, %xmm10
        subsd   %xmm10, %xmm9
        movsd   .LC_11(%rip), %xmm10
        mulsd   %xmm2, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   .LC_1over6(%rip), %xmm9   /* (2 s0 - 7 s1 + 11 s2)/6 */

        movsd   .LC_5(%rip), %xmm10
        mulsd   %xmm2, %xmm10
        subsd   %xmm1, %xmm10
        movsd   .LC_2(%rip), %xmm11
        mulsd   %xmm3, %xmm11
        addsd   %xmm11, %xmm10
        mulsd   .LC_1over6(%rip), %xmm10  /* (-s1 + 5 s2 + 2 s3)/6 */

        movsd   .LC_2(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   .LC_5(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        subsd   %xmm4, %xmm11
        mulsd   .LC_1over6(%rip), %xmm11  /* (2 s2 + 5 s3 - s4)/6 */

        /* candidate polynomials for the left face */
        movsd   .LC_5(%rip), %xmm12
        mulsd   %xmm1, %xmm12
        subsd   %xmm0, %xmm12
        movsd   .LC_2(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   .LC_1over6(%rip), %xmm12  /* (-s0 + 5 s1 + 2 s2)/6 */

        movsd   .LC_2(%rip), %xmm13
        mulsd   %xmm1, %xmm13
        movsd   .LC_5(%rip), %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm14, %xmm13
        subsd   %xmm3, %xmm13
        mulsd   .LC_1over6(%rip), %xmm13  /* (2 s1 + 5 s2 - s3)/6 */

        movsd   .LC_11(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .LC_7(%rip), %xmm14
        mulsd   %xmm3, %xmm14
        subsd   %xmm14, %xmm5
        movsd   .LC_2(%rip), %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm5
        mulsd   .LC_1over6(%rip), %xmm5   /* (11 s2 - 7 s3 + 2 s4)/6 */

        /* right-face value */
        movsd   .LC_01(%rip), %xmm0
        mulsd   %xmm6, %xmm0              /* 0.1 c1 */
        movsd   .LC_06(%rip), %xmm1
        mulsd   %xmm7, %xmm1              /* 0.6 c2 */
        movsd   .LC_03(%rip), %xmm3
        mulsd   %xmm8, %xmm3              /* 0.3 c3 */
        movapd  %xmm0, %xmm4
        addsd   %xmm1, %xmm4
        addsd   %xmm3, %xmm4
        mulsd   %xmm9, %xmm0
        mulsd   %xmm10, %xmm1
        mulsd   %xmm11, %xmm3
        addsd   %xmm1, %xmm0
        addsd   %xmm3, %xmm0
        divsd   %xmm4, %xmm0              /* right */

        /* left-face value */
        movsd   .LC_03(%rip), %xmm1
        mulsd   %xmm6, %xmm1              /* 0.3 c1 */
        movsd   .LC_06(%rip), %xmm3
        mulsd   %xmm7, %xmm3              /* 0.6 c2 */
        movsd   .LC_01(%rip), %xmm4
        mulsd   %xmm8, %xmm4              /* 0.1 c3 */
        movapd  %xmm1, %xmm9
        addsd   %xmm3, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm12, %xmm1
        mulsd   %xmm13, %xmm3
        mulsd   %xmm5, %xmm4
        addsd   %xmm3, %xmm1
        addsd   %xmm4, %xmm1
        divsd   %xmm9, %xmm1              /* left */

        /* mix with the cell value using the flattening coefficient */
        movsd   .LC_one(%rip), %xmm3
        subsd   %xmm15, %xmm3             /* 1 - coefficient */
        mulsd   %xmm15, %xmm0
        mulsd   %xmm15, %xmm1
        movapd  %xmm2, %xmm4
        mulsd   %xmm3, %xmm4
        addsd   %xmm4, %xmm0
        addsd   %xmm4, %xmm1

        /* extremum check */
        movapd  %xmm0, %xmm3
        subsd   %xmm2, %xmm3              /* right - s2 */
        movapd  %xmm2, %xmm4
        subsd   %xmm1, %xmm4              /* s2 - left  */
        mulsd   %xmm4, %xmm3
        xorps   %xmm5, %xmm5
        ucomisd %xmm5, %xmm3
        jbe     .Lbl_mono
        movsd   %xmm0, (%r10,%rcx,8)      /* right-face state */
        movsd   %xmm1, 112(%rsp,%rcx,8)   /* left-face state  */
        jmp     .LrecNxt
.Lbl_mono:
        movsd   %xmm2, (%r10,%rcx,8)
        movsd   %xmm2, 112(%rsp,%rcx,8)
.LrecNxt:
        incq    %rcx
        cmpq    $7, %rcx
        jl      .Lrec

        /* floors for density and pressure of both face states */
        movsd   176(%rsp), %xmm0
        movsd   (%r10), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%r10)
        movsd   112(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 112(%rsp)
        movsd   184(%rsp), %xmm0
        movsd   32(%r10), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%r10)
        movsd   144(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 144(%rsp)

        /* ---------- 3. Riemann solver for face f = c ---------- */
        testq   %r12, %r12
        js      .Lbl_skip                 /* c = -1 : no face yet */

        leaq    (%r12,%r12,4), %rax       /* 5 f */
        leaq    (%rbx,%rax,8), %r9        /* &flux[5 f] */

        /* check for tiny values */
        movsd   168(%rsp), %xmm4
        movsd   (%r11), %xmm0             /* rhoL */
        ucomisd %xmm4, %xmm0
        jb      .Lbl_zero
        movsd   32(%r11), %xmm1           /* pL */
        ucomisd %xmm4, %xmm1
        jb      .Lbl_zero
        movsd   112(%rsp), %xmm2          /* rhoR */
        ucomisd %xmm4, %xmm2
        jb      .Lbl_zero
        movsd   144(%rsp), %xmm3          /* pR */
        ucomisd %xmm4, %xmm3
        jb      .Lbl_zero

        /* --- left side quantities --- */
        movsd   40(%r11), %xmm0
        mulsd   32(%r11), %xmm0
        divsd   (%r11), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, 408(%rsp)          /* cL */
        movsd   8(%r11), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%r11), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%r11), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   (%r11), %xmm1
        mulsd   .LC_half(%rip), %xmm1
        addsd   48(%r11), %xmm1           /* EL */
        movsd   (%r11), %xmm0
        movsd   %xmm0, 208(%rsp)          /* UL0 */
        movsd   8(%r11), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 216(%rsp)          /* UL1 */
        movsd   16(%r11), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, 224(%rsp)          /* UL2 */
        movsd   24(%r11), %xmm4
        mulsd   %xmm0, %xmm4
        movsd   %xmm4, 232(%rsp)          /* UL3 */
        movsd   %xmm1, 240(%rsp)          /* UL4 */
        movsd   %xmm2, 248(%rsp)          /* FL0 */
        movsd   8(%r11), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   32(%r11), %xmm5
        movsd   %xmm5, 256(%rsp)          /* FL1 */
        movsd   %xmm3, %xmm5
        mulsd   8(%r11), %xmm5
        movsd   %xmm5, 264(%rsp)          /* FL2 */
        movsd   %xmm4, %xmm5
        mulsd   8(%r11), %xmm5
        movsd   %xmm5, 272(%rsp)          /* FL3 */
        movsd   %xmm1, %xmm5
        addsd   32(%r11), %xmm5
        mulsd   8(%r11), %xmm5
        movsd   %xmm5, 280(%rsp)          /* FL4 */

        /* --- right side quantities --- */
        movsd   152(%rsp), %xmm0
        mulsd   144(%rsp), %xmm0
        divsd   112(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, 416(%rsp)          /* cR */
        movsd   120(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   128(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   136(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   112(%rsp), %xmm1
        mulsd   .LC_half(%rip), %xmm1
        addsd   160(%rsp), %xmm1          /* ER */
        movsd   112(%rsp), %xmm0
        movsd   %xmm0, 288(%rsp)          /* UR0 */
        movsd   120(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 296(%rsp)          /* UR1 */
        movsd   128(%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, 304(%rsp)          /* UR2 */
        movsd   136(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        movsd   %xmm4, 312(%rsp)          /* UR3 */
        movsd   %xmm1, 320(%rsp)          /* UR4 */
        movsd   %xmm2, 328(%rsp)          /* FR0 */
        movsd   120(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   144(%rsp), %xmm5
        movsd   %xmm5, 336(%rsp)          /* FR1 */
        movsd   %xmm3, %xmm5
        mulsd   120(%rsp), %xmm5
        movsd   %xmm5, 344(%rsp)          /* FR2 */
        movsd   %xmm4, %xmm5
        mulsd   120(%rsp), %xmm5
        movsd   %xmm5, 352(%rsp)          /* FR3 */
        movsd   %xmm1, %xmm5
        addsd   144(%rsp), %xmm5
        mulsd   120(%rsp), %xmm5
        movsd   %xmm5, 360(%rsp)          /* FR4 */

        /* Davis wave-speed estimates */
        movsd   8(%r11), %xmm12
        subsd   408(%rsp), %xmm12
        movsd   120(%rsp), %xmm0
        subsd   416(%rsp), %xmm0
        minsd   %xmm0, %xmm12             /* SL */
        movsd   8(%r11), %xmm13
        addsd   408(%rsp), %xmm13
        movsd   120(%rsp), %xmm0
        addsd   416(%rsp), %xmm0
        maxsd   %xmm0, %xmm13             /* SR */

        /* hybrid selection */
        cmpq    $0, 200(%rsp)
        je      .Lbl_hllc
        movq    (%r14,%r12,8), %rax
        orq     8(%r14,%r12,8), %rax
        jnz     .Lbl_hyb

/* ---------------- HLLC solver ---------------- */
.Lbl_hllc:
        xorps   %xmm0, %xmm0
        ucomisd %xmm0, %xmm12
        jae     .Lbl_wrFL                 /* SL >= 0 : left flux */
        ucomisd %xmm0, %xmm13
        jb      .Lbl_wrFR                 /* SR <  0 : right flux */
        /* contact speed and pressure */
        movsd   %xmm12, %xmm0
        subsd   8(%r11), %xmm0            /* aL = SL - uL */
        movsd   %xmm13, %xmm1
        subsd   120(%rsp), %xmm1          /* aR = SR - uR */
        movsd   (%r11), %xmm2
        mulsd   %xmm0, %xmm2              /* tL */
        movsd   112(%rsp), %xmm3
        mulsd   %xmm1, %xmm3              /* tR */
        movapd  %xmm3, %xmm4
        subsd   %xmm2, %xmm4              /* denominator */
        movsd   120(%rsp), %xmm5
        mulsd   %xmm3, %xmm5
        movsd   8(%r11), %xmm6
        mulsd   %xmm2, %xmm6
        subsd   %xmm6, %xmm5
        addsd   32(%r11), %xmm5
        subsd   144(%rsp), %xmm5
        divsd   %xmm4, %xmm5              /* qs */
        movsd   %xmm5, 424(%rsp)
        movapd  %xmm5, %xmm6
        subsd   8(%r11), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   32(%r11), %xmm6           /* ps */
        movsd   %xmm6, 432(%rsp)
        xorps   %xmm0, %xmm0
        ucomisd %xmm0, %xmm5
        jae     .Lbl_starL
        ucomisd %xmm0, %xmm13
        jae     .Lbl_starR
        jmp     .Lbl_wrFR

.Lbl_starL:
        movsd   %xmm12, 440(%rsp)         /* S = SL */
        movq    %r11, %r8
        leaq    208(%rsp), %rdx
        leaq    248(%rsp), %rcx
        jmp     .Lbl_star
.Lbl_starR:
        movsd   %xmm13, 440(%rsp)         /* S = SR */
        leaq    112(%rsp), %r8
        leaq    288(%rsp), %rdx
        leaq    328(%rsp), %rcx
.Lbl_star:
        movsd   440(%rsp), %xmm0
        subsd   424(%rsp), %xmm0
        movsd   %xmm0, 456(%rsp)          /* S - qs */
        movsd   440(%rsp), %xmm1
        subsd   8(%r8), %xmm1             /* S - u */
        divsd   %xmm0, %xmm1              /* r */
        movsd   %xmm1, 448(%rsp)
        movsd   (%r8), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, 368(%rsp)          /* rho r */
        movsd   424(%rsp), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 376(%rsp)          /* rho r qs */
        movsd   16(%r8), %xmm4
        mulsd   (%r8), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, 384(%rsp)          /* rho v r */
        movsd   24(%r8), %xmm5
        mulsd   (%r8), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 392(%rsp)          /* rho w r */
        movsd   432(%rsp), %xmm6
        mulsd   424(%rsp), %xmm6          /* ps qs */
        movsd   32(%r8), %xmm7
        mulsd   8(%r8), %xmm7             /* p u */
        subsd   %xmm7, %xmm6
        divsd   456(%rsp), %xmm6
        movsd   32(%rdx), %xmm7           /* E */
        mulsd   %xmm1, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, 400(%rsp)          /* E r + (ps qs - p u)/(S-qs) */
        xorq    %rsi, %rsi
.Lbl_starloop:
        movsd   (%rcx,%rsi,8), %xmm0
        movsd   368(%rsp,%rsi,8), %xmm1
        subsd   (%rdx,%rsi,8), %xmm1
        mulsd   440(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r9,%rsi,8)
        incq    %rsi
        cmpq    $5, %rsi
        jl      .Lbl_starloop
        jmp     .Lvisc

/* ---------------- hybrid (HLL) solver ---------------- */
.Lbl_hyb:
        xorps   %xmm0, %xmm0
        ucomisd %xmm0, %xmm12
        ja      .Lbl_wrFL                 /* SL >  0 */
        ucomisd %xmm0, %xmm13
        jb      .Lbl_wrFR                 /* SR <  0 */
        movapd  %xmm13, %xmm10
        subsd   %xmm12, %xmm10            /* SR - SL */
        movapd  %xmm13, %xmm11
        mulsd   %xmm12, %xmm11            /* SR SL */
        xorq    %rsi, %rsi
.Lbl_hll:
        movsd   248(%rsp,%rsi,8), %xmm0
        mulsd   %xmm13, %xmm0
        movsd   328(%rsp,%rsi,8), %xmm1
        mulsd   %xmm12, %xmm1
        subsd   %xmm1, %xmm0
        movsd   288(%rsp,%rsi,8), %xmm1
        subsd   208(%rsp,%rsi,8), %xmm1
        mulsd   %xmm11, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, (%r9,%rsi,8)
        incq    %rsi
        cmpq    $5, %rsi
        jl      .Lbl_hll
        jmp     .Lvisc

.Lbl_wrFL:
        leaq    248(%rsp), %rsi
        jmp     .Lbl_copy
.Lbl_wrFR:
        leaq    328(%rsp), %rsi
.Lbl_copy:
        xorq    %rdx, %rdx
.Lbl_copyloop:
        movsd   (%rsi,%rdx,8), %xmm0
        movsd   %xmm0, (%r9,%rdx,8)
        incq    %rdx
        cmpq    $5, %rdx
        jl      .Lbl_copyloop
        jmp     .Lvisc

.Lbl_zero:
        xorps   %xmm0, %xmm0
        xorq    %rdx, %rdx
.Lbl_zeroloop:
        movsd   %xmm0, (%r9,%rdx,8)
        incq    %rdx
        cmpq    $5, %rdx
        jl      .Lbl_zeroloop

/* ---------------- 4. artificial viscosity ---------------- */
.Lvisc:
        movsd   64(%rbp), %xmm0           /* uA (cell f-1) */
        subsd   120(%rbp), %xmm0          /* - uB (cell f) */
        xorps   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   192(%rsp), %xmm0          /* nu */
        /* mass */
        movsd   56(%rbp), %xmm2
        subsd   112(%rbp), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   (%r9), %xmm2
        movsd   %xmm2, (%r9)
        /* x momentum */
        movsd   56(%rbp), %xmm2
        mulsd   64(%rbp), %xmm2
        movsd   112(%rbp), %xmm3
        mulsd   120(%rbp), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   8(%r9), %xmm2
        movsd   %xmm2, 8(%r9)
        /* y momentum */
        movsd   56(%rbp), %xmm2
        mulsd   72(%rbp), %xmm2
        movsd   112(%rbp), %xmm3
        mulsd   128(%rbp), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   16(%r9), %xmm2
        movsd   %xmm2, 16(%r9)
        /* z momentum */
        movsd   56(%rbp), %xmm2
        mulsd   80(%rbp), %xmm2
        movsd   112(%rbp), %xmm3
        mulsd   136(%rbp), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   24(%r9), %xmm2
        movsd   %xmm2, 24(%r9)
        /* energy */
        movsd   64(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   72(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   80(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   56(%rbp), %xmm1
        mulsd   .LC_half(%rip), %xmm1
        addsd   104(%rbp), %xmm1          /* E_A */
        movsd   120(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   128(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   136(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   112(%rbp), %xmm2
        mulsd   .LC_half(%rip), %xmm2
        addsd   160(%rbp), %xmm2          /* E_B */
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   32(%r9), %xmm1
        movsd   %xmm1, 32(%r9)

.Lbl_skip:
        xchgq   %r10, %r11
        addq    $56, %rbp
        incq    %r12
        cmpq    %r15, %r12
        jle     .Lloop

        addq    $480, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align  16
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.LC_zero:
        .double 0.0
.LC_one:
        .double 1.0
.LC_quarter:
        .double 0.25
.LC_half:
        .double 0.5
.LC_1312:
        .double 1.0833333333333333        /* 13/12 */
.LC_1e36:
        .double 1e-36
.LC_1e99:
        .double 1e-99
.LC_085:
        .double 0.85
.LC_075:
        .double 0.75
.LC_01:
        .double 0.1
.LC_03:
        .double 0.3
.LC_06:
        .double 0.6
.LC_1over6:
        .double 0.16666666666666666
.LC_2:
        .double 2.0
.LC_5:
        .double 5.0
.LC_7:
        .double 7.0
.LC_11:
        .double 11.0
