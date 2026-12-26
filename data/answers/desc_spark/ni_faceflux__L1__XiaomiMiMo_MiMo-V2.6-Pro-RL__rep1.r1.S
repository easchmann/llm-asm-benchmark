/*
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * x86-64, System V ABI, GNU assembler, AT&T syntax.
 */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- stack layout ------------------------------------------
         *  0   tiny         64  n
         *  8   smalldens    72  allocated size
         * 16   smallpres    80  scratch (up to 703)
         * 24   cvisc       704  flat[0 .. n+1]                 (rbp + 0)
         * 32   hybrid      ...  left[0 .. n+1][0..6]           (rbp + 8*(n+2))
         * 40   shock       ...  right[0 .. n+1][0..6]          (rbp + 64*(n+2))
         * 48   flux
         * 56   q
         * --------------------------------------------------------- */
        movq    %rdi, %rbx                 /* rbx = n */
        leaq    2(%rdi), %rax              /* n+2 */
        imulq   $120, %rax, %rax
        addq    $719, %rax                 /* 704 + 15 */
        andq    $-16, %rax
        subq    %rax, %rsp
        movq    %rax, 72(%rsp)

        movsd   %xmm0, 0(%rsp)             /* tiny */
        movsd   %xmm1, 8(%rsp)             /* smalldens */
        movsd   %xmm2, 16(%rsp)            /* smallpres */
        movsd   %xmm3, 24(%rsp)            /* cvisc */
        movq    %rcx, 32(%rsp)             /* hybrid */
        movq    %rdx, 40(%rsp)             /* shock */
        movq    %r8, 48(%rsp)              /* flux */
        movq    %rsi, 56(%rsp)             /* q */
        movq    %rdi, 64(%rsp)             /* n */

        leaq    704(%rsp), %rbp            /* work arrays base */
        movq    %rsi, %r12                 /* r12 = q */
        movq    %rdx, %r13                 /* r13 = shock */
        movq    %r8, %r14                  /* r14 = flux */

/* ==================================================================
 * 1) flattening coefficient, cells c = -1 .. n
 * ================================================================== */
        leaq    112(%r12), %r15            /* q pointer = base of cell -1 */
        movq    %rbp, %r8                  /* flat pointer = flat[-1] */
        leaq    2(%rbx), %r9               /* n+2 iterations */
.Lp1:
        /* d1 = |p[c+1] - p[c-1]| */
        movsd   88(%r15), %xmm0
        subsd   -24(%r15), %xmm0
        andpd   .Labsm(%rip), %xmm0
        /* d2 = |p[c+2] - p[c-2]| */
        movsd   144(%r15), %xmm1
        subsd   -80(%r15), %xmm1
        andpd   .Labsm(%rip), %xmm1
        /* b = d1 / max(d2, 1e-99) */
        movsd   .L1em99(%rip), %xmm2
        maxsd   %xmm1, %xmm2
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3               /* b */
        /* z = d1 / (gamma[c]*p[c]) */
        movsd   40(%r15), %xmm4
        mulsd   32(%r15), %xmm4
        divsd   %xmm4, %xmm0               /* z */
        /* a = max(0, min(1, (0.85 - b)/0.10)) */
        movsd   .L0p85(%rip), %xmm5
        subsd   %xmm3, %xmm5
        divsd   .L0p10(%rip), %xmm5
        movsd   .L1(%rip), %xmm6
        minsd   %xmm5, %xmm6
        maxsd   .Lzero(%rip), %xmm6        /* a */
        /* g = 1 ; maybe max(a, min(1, (0.75 - z)/0.50)) */
        movsd   .L1(%rip), %xmm7
        movsd   64(%r15), %xmm8            /* u[c+1] */
        ucomisd 8(%r15), %xmm8             /* u[c+1] ? u[c] */
        jae     .Lp1g
        movsd   .L0p75(%rip), %xmm9
        subsd   %xmm0, %xmm9
        divsd   .L0p50(%rip), %xmm9
        movsd   .L1(%rip), %xmm10
        minsd   %xmm9, %xmm10
        maxsd   %xmm6, %xmm10
        movapd  %xmm10, %xmm7
.Lp1g:
        minsd   .L1(%rip), %xmm7
        movsd   %xmm7, (%r8)               /* flat[c] */
        addq    $56, %r15
        addq    $8, %r8
        decq    %r9
        jnz     .Lp1

/* ==================================================================
 * 2) face states, cells c = -1 .. n, variables k = 0 .. 6
 * ================================================================== */
        leaq    112(%r12), %r15            /* q pointer of cell -1 */
        movq    %rbp, %r8                  /* flat pointer of cell -1 */
        leaq    16(%rbp,%rbx,8), %r10      /* left base */
        movq    %rbx, %rax
        imulq   $64, %rax, %rax
        leaq    128(%rbp,%rax), %r11       /* right base */
        leaq    2(%rbx), %r9

.Lp2top:
        xorl    %ecx, %ecx                 /* k = 0 */
.Lp2k:
        movsd   -112(%r15,%rcx,8), %xmm0   /* s0 */
        movsd   -56(%r15,%rcx,8), %xmm1    /* s1 */
        movsd   0(%r15,%rcx,8), %xmm2      /* s2 */
        movsd   56(%r15,%rcx,8), %xmm3     /* s3 */
        movsd   112(%r15,%rcx,8), %xmm4    /* s4 */

        /* R1 */
        movapd  %xmm0, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm1, %xmm6
        mulsd   .L7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .L11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        divsd   .L6(%rip), %xmm5
        movsd   %xmm5, 80(%rsp)            /* R1 */
        /* R2 */
        movapd  %xmm2, %xmm5
        mulsd   .L5(%rip), %xmm5
        subsd   %xmm1, %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        divsd   .L6(%rip), %xmm5
        movsd   %xmm5, 88(%rsp)            /* R2 */
        /* R3 */
        movapd  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .L5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        divsd   .L6(%rip), %xmm5
        movsd   %xmm5, 96(%rsp)            /* R3 */
        /* L1 */
        movapd  %xmm1, %xmm5
        mulsd   .L5(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movapd  %xmm2, %xmm6
        addsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        divsd   .L6(%rip), %xmm5
        movsd   %xmm5, 104(%rsp)           /* L1 */
        /* L2 */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .L5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        divsd   .L6(%rip), %xmm5
        movsd   %xmm5, 112(%rsp)           /* L2 */
        /* L3 */
        movapd  %xmm2, %xmm5
        mulsd   .L11(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .L7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        addsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        divsd   .L6(%rip), %xmm5
        movsd   %xmm5, 120(%rsp)           /* L3 */

        /* b1 */
        movapd  %xmm0, %xmm5
        movapd  %xmm1, %xmm6
        addsd   %xmm6, %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lk1312(%rip), %xmm5
        movapd  %xmm0, %xmm6
        movapd  %xmm1, %xmm7
        mulsd   .L4(%rip), %xmm7
        subsd   %xmm7, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   .L3(%rip), %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .L0p25(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 128(%rsp)           /* b1 */
        /* b2 */
        movapd  %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        addsd   %xmm6, %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lk1312(%rip), %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .L0p25(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 136(%rsp)           /* b2 */
        /* b3 */
        movapd  %xmm2, %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm6, %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lk1312(%rip), %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .L3(%rip), %xmm6
        movapd  %xmm3, %xmm7
        mulsd   .L4(%rip), %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .L0p25(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 144(%rsp)           /* b3 */

        /* tau = |b1 - b3| */
        movsd   128(%rsp), %xmm5
        subsd   144(%rsp), %xmm5
        andpd   .Labsm(%rip), %xmm5
        movsd   %xmm5, 152(%rsp)           /* tau */

        /* c1, c2, c3 */
        movapd  %xmm5, %xmm6
        movsd   128(%rsp), %xmm7
        addsd   .L1em36(%rip), %xmm7
        divsd   %xmm7, %xmm6
        addsd   .L1(%rip), %xmm6
        movsd   %xmm6, 160(%rsp)           /* c1 */
        movapd  %xmm5, %xmm6
        movsd   136(%rsp), %xmm7
        addsd   .L1em36(%rip), %xmm7
        divsd   %xmm7, %xmm6
        addsd   .L1(%rip), %xmm6
        movsd   %xmm6, 168(%rsp)           /* c2 */
        movapd  %xmm5, %xmm6
        movsd   144(%rsp), %xmm7
        addsd   .L1em36(%rip), %xmm7
        divsd   %xmm7, %xmm6
        addsd   .L1(%rip), %xmm6
        movsd   %xmm6, 176(%rsp)           /* c3 */

        /* right biased state r */
        movsd   160(%rsp), %xmm5
        mulsd   .L0p1(%rip), %xmm5
        movsd   168(%rsp), %xmm6
        mulsd   .L0p6(%rip), %xmm6
        movsd   176(%rsp), %xmm7
        mulsd   .L0p3(%rip), %xmm7
        movapd  %xmm5, %xmm0
        addsd   %xmm6, %xmm0
        addsd   %xmm7, %xmm0
        divsd   %xmm0, %xmm5
        divsd   %xmm0, %xmm6
        divsd   %xmm0, %xmm7
        mulsd   80(%rsp), %xmm5
        mulsd   88(%rsp), %xmm6
        mulsd   96(%rsp), %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        movapd  %xmm5, %xmm8               /* r */

        /* left biased state l */
        movsd   160(%rsp), %xmm5
        mulsd   .L0p3(%rip), %xmm5
        movsd   168(%rsp), %xmm6
        mulsd   .L0p6(%rip), %xmm6
        movsd   176(%rsp), %xmm7
        mulsd   .L0p1(%rip), %xmm7
        movapd  %xmm5, %xmm0
        addsd   %xmm6, %xmm0
        addsd   %xmm7, %xmm0
        divsd   %xmm0, %xmm5
        divsd   %xmm0, %xmm6
        divsd   %xmm0, %xmm7
        mulsd   104(%rsp), %xmm5
        mulsd   112(%rsp), %xmm6
        mulsd   120(%rsp), %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        movapd  %xmm5, %xmm9               /* l */

        /* l = flat*l + (1-flat)*s2 ; r = flat*r + (1-flat)*s2 */
        movsd   0(%r15,%rcx,8), %xmm2      /* s2 */
        movsd   0(%r8), %xmm10             /* flat[c] */
        movapd  %xmm9, %xmm11
        mulsd   %xmm10, %xmm11
        movsd   .L1(%rip), %xmm12
        subsd   %xmm10, %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11             /* l */
        movapd  %xmm8, %xmm13
        mulsd   %xmm10, %xmm13
        movsd   .L1(%rip), %xmm12
        subsd   %xmm10, %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm13             /* r */

        /* monotonicity: if (r-s2)*(s2-l) <= 0 then l = r = s2 */
        movapd  %xmm13, %xmm12
        subsd   %xmm2, %xmm12
        movapd  %xmm2, %xmm14
        subsd   %xmm11, %xmm14
        mulsd   %xmm14, %xmm12
        comisd  .Lzero(%rip), %xmm12
        jp      .Lp2st
        ja      .Lp2st
        movapd  %xmm2, %xmm11
        movapd  %xmm2, %xmm13
.Lp2st:
        movsd   %xmm11, 0(%r10,%rcx,8)     /* left[c][k] */
        movsd   %xmm13, 0(%r11,%rcx,8)     /* right[c][k] */

        incq    %rcx
        cmpq    $7, %rcx
        jne     .Lp2k

        /* floors */
        movsd   0(%r10), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 0(%r10)
        movsd   32(%r10), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 32(%r10)
        movsd   0(%r11), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 0(%r11)
        movsd   32(%r11), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 32(%r11)

        addq    $56, %r15
        addq    $8, %r8
        addq    $56, %r10
        addq    $56, %r11
        decq    %r9
        jnz     .Lp2top

/* ==================================================================
 * 3)+4) Riemann flux and artificial viscosity, faces f = 0 .. n
 * ================================================================== */
        movq    %rbx, %rax
        imulq   $64, %rax, %rax
        leaq    128(%rbp,%rax), %r15       /* L = right[f-1] */
        leaq    16(%rbp,%rbx,8), %rax
        leaq    56(%rax), %r8              /* R = left[f] */
        movq    %r13, %r9                  /* shock pointer */
        movq    %r14, %r10                 /* flux pointer */
        leaq    112(%r12), %r11            /* q base of cell f-1 */
        leaq    1(%rbx), %rdi              /* n+1 faces */

.Lp3top:
        /* tiny test */
        movsd   0(%r15), %xmm0
        minsd   0(%r8), %xmm0
        minsd   32(%r15), %xmm0
        minsd   32(%r8), %xmm0
        comisd  0(%rsp), %xmm0
        jb      .Lzflux

        /* sound speeds */
        movsd   40(%r15), %xmm0
        mulsd   32(%r15), %xmm0
        divsd   0(%r15), %xmm0
        sqrtsd  %xmm0, %xmm0               /* c_L */
        movsd   40(%r8), %xmm1
        mulsd   32(%r8), %xmm1
        divsd   0(%r8), %xmm1
        sqrtsd  %xmm1, %xmm1               /* c_R */

        /* SL, SR */
        movsd   8(%r15), %xmm2             /* u_L */
        movapd  %xmm2, %xmm3
        subsd   %xmm0, %xmm3
        movapd  %xmm2, %xmm4
        addsd   %xmm0, %xmm4
        movsd   8(%r8), %xmm5              /* u_R */
        movapd  %xmm5, %xmm6
        subsd   %xmm1, %xmm6
        movapd  %xmm5, %xmm7
        addsd   %xmm1, %xmm7
        minsd   %xmm6, %xmm3               /* SL */
        maxsd   %xmm7, %xmm4               /* SR */
        movsd   %xmm3, 240(%rsp)
        movsd   %xmm4, 248(%rsp)

        /* ---- U_L and F_L ---- */
        movsd   0(%r15), %xmm0             /* rho */
        movsd   8(%r15), %xmm1             /* u */
        movsd   16(%r15), %xmm2            /* v */
        movsd   24(%r15), %xmm3            /* w */
        movsd   32(%r15), %xmm4            /* p */
        movsd   48(%r15), %xmm5            /* re */
        movsd   %xmm0, 352(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 360(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, 368(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, 376(%rsp)
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   .L0p5(%rip), %xmm0
        mulsd   %xmm6, %xmm0
        addsd   %xmm5, %xmm0
        movsd   %xmm0, 384(%rsp)
        movsd   352(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 392(%rsp)
        movsd   360(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   %xmm4, %xmm6
        movsd   %xmm6, 400(%rsp)
        movsd   368(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 408(%rsp)
        movsd   376(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 416(%rsp)
        movsd   384(%rsp), %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 424(%rsp)

        /* ---- U_R and F_R ---- */
        movsd   0(%r8), %xmm0
        movsd   8(%r8), %xmm1
        movsd   16(%r8), %xmm2
        movsd   24(%r8), %xmm3
        movsd   32(%r8), %xmm4
        movsd   48(%r8), %xmm5
        movsd   %xmm0, 432(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 440(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, 448(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, 456(%rsp)
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   .L0p5(%rip), %xmm0
        mulsd   %xmm6, %xmm0
        addsd   %xmm5, %xmm0
        movsd   %xmm0, 464(%rsp)
        movsd   432(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 472(%rsp)
        movsd   440(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   %xmm4, %xmm6
        movsd   %xmm6, 480(%rsp)
        movsd   448(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 488(%rsp)
        movsd   456(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 496(%rsp)
        movsd   464(%rsp), %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 504(%rsp)

        /* ---- solver selection ---- */
        movq    32(%rsp), %rax
        testq   %rax, %rax
        jz      .Lstd
        movq    0(%r9), %rax               /* shock of cell f-1 */
        orq     8(%r9), %rax               /* shock of cell f    */
        jz      .Lstd

        /* hybrid: HLL in shocked regions */
        movsd   240(%rsp), %xmm0
        comisd  .Lzero(%rip), %xmm0
        ja      .LcopyL                    /* SL > 0  -> F_L */
        movsd   248(%rsp), %xmm0
        comisd  .Lzero(%rip), %xmm0
        jb      .LcopyR                    /* SR < 0  -> F_R */
        jmp     .Lhll

.Lstd:
        movsd   240(%rsp), %xmm0
        comisd  .Lzero(%rip), %xmm0
        jae     .LcopyL                    /* SL >= 0 -> F_L */
        movsd   248(%rsp), %xmm0
        comisd  .Lzero(%rip), %xmm0
        jb      .LcopyR                    /* SR < 0  -> F_R */
        jmp     .Lhllc

.LcopyL:
        movsd   392(%rsp), %xmm0
        movsd   %xmm0, 256(%rsp)
        movsd   400(%rsp), %xmm0
        movsd   %xmm0, 264(%rsp)
        movsd   408(%rsp), %xmm0
        movsd   %xmm0, 272(%rsp)
        movsd   416(%rsp), %xmm0
        movsd   %xmm0, 280(%rsp)
        movsd   424(%rsp), %xmm0
        movsd   %xmm0, 288(%rsp)
        jmp     .Lvisc

.LcopyR:
        movsd   472(%rsp), %xmm0
        movsd   %xmm0, 256(%rsp)
        movsd   480(%rsp), %xmm0
        movsd   %xmm0, 264(%rsp)
        movsd   488(%rsp), %xmm0
        movsd   %xmm0, 272(%rsp)
        movsd   496(%rsp), %xmm0
        movsd   %xmm0, 280(%rsp)
        movsd   504(%rsp), %xmm0
        movsd   %xmm0, 288(%rsp)
        jmp     .Lvisc

.Lzflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 256(%rsp)
        movsd   %xmm0, 264(%rsp)
        movsd   %xmm0, 272(%rsp)
        movsd   %xmm0, 280(%rsp)
        movsd   %xmm0, 288(%rsp)
        jmp     .Lvisc

        /* ---- HLL ---- */
.Lhll:
        movsd   248(%rsp), %xmm8           /* SR */
        movsd   240(%rsp), %xmm9           /* SL */
        movapd  %xmm8, %xmm10
        mulsd   %xmm9, %xmm10              /* SR*SL */
        movapd  %xmm8, %xmm11
        subsd   %xmm9, %xmm11              /* SR-SL */
        xorl    %ecx, %ecx
.Lhllloop:
        movsd   392(%rsp,%rcx,8), %xmm0
        mulsd   %xmm8, %xmm0
        movsd   472(%rsp,%rcx,8), %xmm1
        mulsd   %xmm9, %xmm1
        subsd   %xmm1, %xmm0               /* SR*FL - SL*FR */
        movsd   432(%rsp,%rcx,8), %xmm1
        subsd   352(%rsp,%rcx,8), %xmm1
        mulsd   %xmm10, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm11, %xmm0
        movsd   %xmm0, 256(%rsp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jne     .Lhllloop
        jmp     .Lvisc

        /* ---- HLLC ---- */
.Lhllc:
        movsd   240(%rsp), %xmm0
        subsd   8(%r15), %xmm0
        mulsd   0(%r15), %xmm0
        movsd   %xmm0, 296(%rsp)           /* lm */
        movsd   248(%rsp), %xmm1
        subsd   8(%r8), %xmm1
        mulsd   0(%r8), %xmm1
        movsd   %xmm1, 304(%rsp)           /* rm */
        movapd  %xmm1, %xmm2
        mulsd   8(%r8), %xmm2
        movsd   296(%rsp), %xmm3
        mulsd   8(%r15), %xmm3
        subsd   %xmm3, %xmm2
        addsd   32(%r15), %xmm2
        subsd   32(%r8), %xmm2
        movsd   304(%rsp), %xmm3
        subsd   296(%rsp), %xmm3
        divsd   %xmm3, %xmm2
        movsd   %xmm2, 312(%rsp)           /* qs */
        movsd   %xmm2, %xmm3
        subsd   8(%r15), %xmm3
        mulsd   296(%rsp), %xmm3
        addsd   32(%r15), %xmm3
        movsd   %xmm3, 320(%rsp)           /* ps */

        /* select side K and wave speed S */
        movq    %r15, %rsi
        leaq    352(%rsp), %rdx
        leaq    392(%rsp), %rax
        movsd   240(%rsp), %xmm4
        comisd  .Lzero(%rip), %xmm2        /* qs ? 0 */
        jae     .Lkk
        movq    %r8, %rsi
        leaq    432(%rsp), %rdx
        leaq    472(%rsp), %rax
        movsd   248(%rsp), %xmm4
.Lkk:
        movsd   %xmm4, 328(%rsp)           /* S */
        movapd  %xmm4, %xmm5
        subsd   8(%rsi), %xmm5
        movsd   %xmm5, 336(%rsp)           /* nk = S - u_K */
        movapd  %xmm4, %xmm6
        subsd   %xmm2, %xmm6
        movsd   %xmm6, 344(%rsp)           /* dk = S - qs */

        movsd   0(%rsi), %xmm7
        mulsd   %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        movsd   %xmm7, 512(%rsp)           /* Us0 = rho_K*nk/dk */
        movapd  %xmm7, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 520(%rsp)           /* Us1 = Us0*qs */
        movsd   16(%rdx), %xmm8
        mulsd   %xmm5, %xmm8
        divsd   %xmm6, %xmm8
        movsd   %xmm8, 528(%rsp)           /* Us2 */
        movsd   24(%rdx), %xmm8
        mulsd   %xmm5, %xmm8
        divsd   %xmm6, %xmm8
        movsd   %xmm8, 536(%rsp)           /* Us3 */
        movsd   32(%rdx), %xmm8
        mulsd   %xmm5, %xmm8
        movsd   320(%rsp), %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        movsd   32(%rsi), %xmm9
        mulsd   8(%rsi), %xmm9
        subsd   %xmm9, %xmm8
        divsd   %xmm6, %xmm8
        movsd   %xmm8, 544(%rsp)           /* Us4 */

        xorl    %ecx, %ecx
.Lkkloop:
        movsd   512(%rsp,%rcx,8), %xmm0
        subsd   (%rdx,%rcx,8), %xmm0
        mulsd   328(%rsp), %xmm0
        addsd   (%rax,%rcx,8), %xmm0
        movsd   %xmm0, 256(%rsp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jne     .Lkkloop
        jmp     .Lvisc

        /* ---- artificial viscosity ---- */
.Lvisc:
        movsd   24(%rsp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        je      .Lstore

        /* C_A (cell f-1) */
        movsd   0(%r11), %xmm0
        movsd   %xmm0, 552(%rsp)
        movsd   8(%r11), %xmm1
        movsd   16(%r11), %xmm2
        movsd   24(%r11), %xmm3
        movapd  %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, 560(%rsp)
        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, 568(%rsp)
        movapd  %xmm0, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, 576(%rsp)
        movapd  %xmm1, %xmm4
        mulsd   %xmm1, %xmm4
        movapd  %xmm2, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        movapd  %xmm3, %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        mulsd   .L0p5(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   48(%r11), %xmm0
        movsd   %xmm0, 584(%rsp)

        /* C_B (cell f) */
        movsd   56(%r11), %xmm0
        movsd   %xmm0, 592(%rsp)
        movsd   64(%r11), %xmm1
        movsd   72(%r11), %xmm2
        movsd   80(%r11), %xmm3
        movapd  %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, 600(%rsp)
        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, 608(%rsp)
        movapd  %xmm0, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, 616(%rsp)
        movapd  %xmm1, %xmm4
        mulsd   %xmm1, %xmm4
        movapd  %xmm2, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        movapd  %xmm3, %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        mulsd   .L0p5(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   104(%r11), %xmm0
        movsd   %xmm0, 624(%rsp)

        /* nu = cvisc*max(u_A - u_B, 0) */
        movsd   8(%r11), %xmm0
        subsd   64(%r11), %xmm0
        maxsd   .Lzero(%rip), %xmm0
        mulsd   24(%rsp), %xmm0

        xorl    %ecx, %ecx
.Lvisloop:
        movsd   552(%rsp,%rcx,8), %xmm1
        subsd   592(%rsp,%rcx,8), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   256(%rsp,%rcx,8), %xmm1
        movsd   %xmm1, 256(%rsp,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jne     .Lvisloop

        /* ---- store flux and advance ---- */
.Lstore:
        movsd   256(%rsp), %xmm0
        movsd   %xmm0, 0(%r10)
        movsd   264(%rsp), %xmm0
        movsd   %xmm0, 8(%r10)
        movsd   272(%rsp), %xmm0
        movsd   %xmm0, 16(%r10)
        movsd   280(%rsp), %xmm0
        movsd   %xmm0, 24(%r10)
        movsd   288(%rsp), %xmm0
        movsd   %xmm0, 32(%r10)

        addq    $56, %r15
        addq    $56, %r8
        addq    $8, %r9
        addq    $40, %r10
        addq    $56, %r11
        decq    %rdi
        jnz     .Lp3top

        /* ---- epilogue ---- */
        addq    72(%rsp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align 16
.Labsm:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align 8
.Lzero:     .double 0.0
.L1:        .double 1.0
.L3:        .double 3.0
.L4:        .double 4.0
.L5:        .double 5.0
.L6:        .double 6.0
.L7:        .double 7.0
.L11:       .double 11.0
.L0p5:      .double 0.5
.L0p25:     .double 0.25
.L0p50:     .double 0.50
.L0p75:     .double 0.75
.L0p85:     .double 0.85
.L0p10:     .double 0.10
.L0p1:      .double 0.1
.L0p6:      .double 0.6
.L0p3:      .double 0.3
.L1em99:    .double 1e-99
.L1em36:    .double 1e-36
.Lk1312:    .quad   0x3FF1555555555555   /* 13.0/12.0 */
