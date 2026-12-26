/*
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux);
 *
 *  System V AMD64 ABI:
 *      rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 *      xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux
 *
 *  q: 7 doubles (rho,u,v,w,p,gamma,eint) per cell, cells -4..n+3.
 *  Cell i base = q + 56*(i+4).
 *
 *  Stack frame (512 bytes):
 *   0   n              8  hybrid       16 cvisc        24 tiny
 *  32   smalldens     40  smallpres    48 coef         56 1-coef
 *  64   Lst[0..6]   (R[c-1], right-face value of cell c-1  => LEFT state of face c)
 * 120   Rst[0..6]   (L[c],   left-face  value of cell c    => RIGHT state of face c)
 * 176   Rn[0..6]    (R[c],   right-face value of cell c)
 * 232   c1        240 c2         248 c3
 * 256   UL[0..4]  296 UR[0..4]   (later UA, UB for viscosity)
 * 336   FL[0..4]  376 FR[0..4]
 * 416   SL 424 SR 432 qs 440 ps 448 csL 456 EL 464 csR 472 ER 480 r 488 S-qs
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        subq    $512, %rsp
        movq    %rdi, 0(%rsp)            /* n */
        movq    %rcx, 8(%rsp)            /* hybrid */
        movsd   %xmm3, 16(%rsp)          /* cvisc */
        movsd   %xmm0, 24(%rsp)          /* tiny */
        movsd   %xmm1, 32(%rsp)          /* smalldens */
        movsd   %xmm2, 40(%rsp)          /* smallpres */

        leaq    168(%rsi), %r11          /* &q cell c=-1 */
        movq    $-1, %r9
        jmp     .Ltest

.Lcell:
        /* ============ 1. flattening coefficient ============ */
        movsd   .LC_one(%rip), %xmm10
        leaq    -56(%r11), %rax          /* base of cell j = c-1 */
        movl    $3, %ecx
.Lflat:
        /* d = |p_{j+1} - p_{j-1}| */
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0
        andpd   .LC_abs(%rip), %xmm0
        /* denom = max(|p_{j+2} - p_{j-2}|, 1e-99) */
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1
        andpd   .LC_abs(%rip), %xmm1
        maxsd   .LC_1e99(%rip), %xmm1
        /* beta = d / denom */
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        /* z = d / (gamma_j * p_j) */
        movsd   40(%rax), %xmm3
        mulsd   32(%rax), %xmm3
        divsd   %xmm3, %xmm0
        /* if u_{j+1} < u_{j-1} ... else value = 1 */
        movsd   64(%rax), %xmm4
        comisd  -48(%rax), %xmm4
        jae     .Lflat1
        movsd   .LC_085(%rip), %xmm5
        subsd   %xmm2, %xmm5             /* 0.85 - beta */
        divsd   .LC_01(%rip), %xmm5      /* /0.1 */
        maxsd   .LC_zero(%rip), %xmm5
        minsd   .LC_one(%rip), %xmm5     /* clamp [0,1] */
        movsd   .LC_075(%rip), %xmm6
        subsd   %xmm0, %xmm6             /* 0.75 - z */
        divsd   .LC_half(%rip), %xmm6    /* /0.5 */
        minsd   .LC_one(%rip), %xmm6     /* cap 1 */
        maxsd   %xmm6, %xmm5
        minsd   %xmm5, %xmm10
.Lflat1:
        addq    $56, %rax
        decl    %ecx
        jnz     .Lflat
        movsd   %xmm10, 48(%rsp)         /* coef */
        movsd   .LC_one(%rip), %xmm0
        subsd   %xmm10, %xmm0
        movsd   %xmm0, 56(%rsp)          /* 1 - coef */

        /* ============ 2. WENO5 reconstruction ============ */
        movq    %r11, %rax
        xorl    %ecx, %ecx
.Lrec:
        movsd   -112(%rax), %xmm0        /* s0 */
        movsd   -56(%rax), %xmm1         /* s1 */
        movsd   (%rax), %xmm2            /* s2 */
        movsd   56(%rax), %xmm3          /* s3 */
        movsd   112(%rax), %xmm4         /* s4 */

        /* b1 */
        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6
        addsd   %xmm5, %xmm5
        movsd   %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_quart(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, 232(%rsp)

        /* b2 */
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6
        movsd   %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_quart(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, 240(%rsp)

        /* b3 */
        movsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm2, %xmm5
        movsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm7
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC_quart(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 248(%rsp)

        /* tau and c_k */
        movsd   232(%rsp), %xmm5
        subsd   248(%rsp), %xmm5
        andpd   .LC_abs(%rip), %xmm5
        movsd   232(%rsp), %xmm6
        addsd   .LC_1e36(%rip), %xmm6
        movsd   %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .LC_one(%rip), %xmm7
        movsd   %xmm7, 232(%rsp)         /* c1 */
        movsd   240(%rsp), %xmm6
        addsd   .LC_1e36(%rip), %xmm6
        movsd   %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .LC_one(%rip), %xmm7
        movsd   %xmm7, 240(%rsp)         /* c2 */
        movsd   248(%rsp), %xmm6
        addsd   .LC_1e36(%rip), %xmm6
        movsd   %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .LC_one(%rip), %xmm7
        movsd   %xmm7, 248(%rsp)         /* c3 */

        /* right-face value (weights .1 c1, .6 c2, .3 c3) */
        movsd   232(%rsp), %xmm5
        mulsd   .LC_01(%rip), %xmm5
        movsd   240(%rsp), %xmm6
        mulsd   .LC_w06(%rip), %xmm6
        movsd   248(%rsp), %xmm7
        mulsd   .LC_w03(%rip), %xmm7
        movsd   %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8             /* sum w */
        movsd   %xmm0, %xmm9
        addsd   %xmm9, %xmm9
        movsd   %xmm1, %xmm10
        mulsd   .LC_7(%rip), %xmm10
        subsd   %xmm10, %xmm9
        movsd   %xmm2, %xmm10
        mulsd   .LC_11(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   .LC_6(%rip), %xmm9
        mulsd   %xmm9, %xmm5
        movsd   %xmm2, %xmm9
        mulsd   .LC_5(%rip), %xmm9
        subsd   %xmm1, %xmm9
        movsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        divsd   .LC_6(%rip), %xmm9
        mulsd   %xmm9, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm9
        movsd   %xmm3, %xmm10
        mulsd   .LC_5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm4, %xmm9
        divsd   .LC_6(%rip), %xmm9
        mulsd   %xmm9, %xmm7
        addsd   %xmm7, %xmm5
        divsd   %xmm8, %xmm5

        /* left-face value (weights .3 c1, .6 c2, .1 c3) */
        movsd   232(%rsp), %xmm6
        mulsd   .LC_w03(%rip), %xmm6
        movsd   240(%rsp), %xmm7
        mulsd   .LC_w06(%rip), %xmm7
        movsd   248(%rsp), %xmm8
        mulsd   .LC_01(%rip), %xmm8
        movsd   %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        addsd   %xmm8, %xmm9
        movsd   %xmm1, %xmm10
        mulsd   .LC_5(%rip), %xmm10
        subsd   %xmm0, %xmm10
        movsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        divsd   .LC_6(%rip), %xmm10
        mulsd   %xmm10, %xmm6
        movsd   %xmm1, %xmm10
        addsd   %xmm10, %xmm10
        movsd   %xmm2, %xmm11
        mulsd   .LC_5(%rip), %xmm11
        addsd   %xmm11, %xmm10
        subsd   %xmm3, %xmm10
        divsd   .LC_6(%rip), %xmm10
        mulsd   %xmm10, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm2, %xmm10
        mulsd   .LC_11(%rip), %xmm10
        movsd   %xmm3, %xmm11
        mulsd   .LC_7(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        divsd   .LC_6(%rip), %xmm10
        mulsd   %xmm10, %xmm8
        addsd   %xmm8, %xmm6
        divsd   %xmm9, %xmm6

        /* mix with cell value */
        movsd   56(%rsp), %xmm7
        mulsd   %xmm2, %xmm7
        mulsd   48(%rsp), %xmm5
        addsd   %xmm7, %xmm5             /* right */
        mulsd   48(%rsp), %xmm6
        addsd   %xmm7, %xmm6             /* left */

        /* extremum clamp */
        movsd   %xmm5, %xmm8
        subsd   %xmm2, %xmm8
        movsd   %xmm2, %xmm9
        subsd   %xmm6, %xmm9
        mulsd   %xmm9, %xmm8
        comisd  .LC_zero(%rip), %xmm8
        jbe     .Lrecmono
.Lrecst:
        movsd   %xmm5, 176(%rsp,%rcx,8)  /* Rn[v] */
        movsd   %xmm6, 120(%rsp,%rcx,8)  /* Rst[v] = left-face of cell c = RIGHT state of face c */
        addq    $8, %rax
        incl    %ecx
        cmpl    $7, %ecx
        jl      .Lrec
        jmp     .Lfloors
.Lrecmono:
        movsd   %xmm2, %xmm5
        movsd   %xmm2, %xmm6
        jmp     .Lrecst

.Lfloors:
        movsd   120(%rsp), %xmm0
        maxsd   32(%rsp), %xmm0
        movsd   %xmm0, 120(%rsp)
        movsd   176(%rsp), %xmm0
        maxsd   32(%rsp), %xmm0
        movsd   %xmm0, 176(%rsp)
        movsd   152(%rsp), %xmm0
        maxsd   40(%rsp), %xmm0
        movsd   %xmm0, 152(%rsp)
        movsd   208(%rsp), %xmm0
        maxsd   40(%rsp), %xmm0
        movsd   %xmm0, 208(%rsp)

        /* Face f=c exists only for c >= 0 */
        testq   %r9, %r9
        js      .Lnext

        leaq    (%r9,%r9,4), %r10
        leaq    (%r8,%r10,8), %r10       /* &flux[5*f] */

        /* ============ 3. Riemann solver ============ */
        /* LEFT state of face f comes from base 64  ( = R[f-1] ) */
        /* RIGHT state of face f comes from base 120 ( = L[f]   ) */

        /* ---- tiny check first (0 < x < tiny -> zero) ---- */
        movsd   24(%rsp), %xmm15
        movsd   64(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jbe     1f
        comisd  %xmm15, %xmm0
        jb      .Lzeroflux
1:      movsd   120(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jbe     2f
        comisd  %xmm15, %xmm0
        jb      .Lzeroflux
2:      movsd   96(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jbe     3f
        comisd  %xmm15, %xmm0
        jb      .Lzeroflux
3:      movsd   152(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jbe     4f
        comisd  %xmm15, %xmm0
        jb      .Lzeroflux
4:

        /* ---- LEFT state ---- */
        movsd   64(%rsp), %xmm0          /* rhoL */
        movsd   72(%rsp), %xmm1          /* uL */
        movsd   80(%rsp), %xmm2          /* vL */
        movsd   88(%rsp), %xmm3          /* wL */
        movsd   96(%rsp), %xmm4          /* pL */
        movsd   104(%rsp), %xmm5         /* gL */
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, 448(%rsp)         /* csL */
        movsd   %xmm1, %xmm6
        mulsd   %xmm6, %xmm6
        movsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm6
        mulsd   %xmm0, %xmm6
        mulsd   .LC_half(%rip), %xmm6
        addsd   112(%rsp), %xmm6         /* EL = .5 rhoL(vel²) + eL */
        movsd   %xmm6, 456(%rsp)
        movsd   %xmm0, 256(%rsp)         /* UL[0] */
        movsd   %xmm0, %xmm5
        mulsd   %xmm1, %xmm5             /* rhoL uL */
        movsd   %xmm5, 264(%rsp)
        movsd   %xmm0, %xmm5
        mulsd   %xmm2, %xmm5             /* rhoL vL */
        movsd   %xmm5, 272(%rsp)
        movsd   %xmm0, %xmm5
        mulsd   %xmm3, %xmm5             /* rhoL wL */
        movsd   %xmm5, 280(%rsp)
        movsd   %xmm6, 288(%rsp)
        movsd   264(%rsp), %xmm5
        movsd   %xmm5, 336(%rsp)         /* FL[0] */
        mulsd   %xmm1, %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 344(%rsp)         /* FL[1] */
        movsd   264(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 352(%rsp)
        movsd   264(%rsp), %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 360(%rsp)
        movsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 368(%rsp)

        /* ---- RIGHT state ---- */
        movsd   120(%rsp), %xmm0         /* rhoR */
        movsd   128(%rsp), %xmm1         /* uR */
        movsd   136(%rsp), %xmm2         /* vR */
        movsd   144(%rsp), %xmm3         /* wR */
        movsd   152(%rsp), %xmm4         /* pR */
        movsd   160(%rsp), %xmm5         /* gR */
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, 464(%rsp)         /* csR */
        movsd   %xmm1, %xmm6
        mulsd   %xmm6, %xmm6
        movsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm6
        mulsd   %xmm0, %xmm6
        mulsd   .LC_half(%rip), %xmm6
        addsd   168(%rsp), %xmm6         /* ER */
        movsd   %xmm6, 472(%rsp)
        movsd   %xmm0, 296(%rsp)
        movsd   %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 304(%rsp)
        movsd   %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 312(%rsp)
        movsd   %xmm0, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 320(%rsp)
        movsd   %xmm6, 328(%rsp)
        movsd   304(%rsp), %xmm5
        movsd   %xmm5, 376(%rsp)         /* FR[0] */
        mulsd   %xmm1, %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 384(%rsp)
        movsd   304(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 392(%rsp)
        movsd   304(%rsp), %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 400(%rsp)
        movsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 408(%rsp)

        /* ---- Davis wave speeds ---- */
        movsd   72(%rsp), %xmm0
        subsd   448(%rsp), %xmm0
        movsd   128(%rsp), %xmm1
        subsd   464(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 416(%rsp)         /* SL */
        movsd   72(%rsp), %xmm0
        addsd   448(%rsp), %xmm0
        movsd   128(%rsp), %xmm1
        addsd   464(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 424(%rsp)         /* SR */

        /* ---- solver selection ---- */
        cmpq    $0, 8(%rsp)
        je      .Lhllc
        movq    (%rdx,%r9,8), %rdi
        orq     8(%rdx,%r9,8), %rdi
        jne     .Lhll

.Lhllc:
        movsd   416(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jae     .LfluxFL                  /* SL >= 0 */
        movsd   424(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jb      .LfluxFR                  /* SR < 0 */

        /* qs */
        movsd   424(%rsp), %xmm0
        subsd   128(%rsp), %xmm0          /* SR - uR */
        movsd   416(%rsp), %xmm1
        subsd   72(%rsp), %xmm1           /* SL - uL */
        movsd   120(%rsp), %xmm2          /* rhoR */
        movsd   %xmm2, %xmm3
        mulsd   %xmm0, %xmm3              /* rhoR(SR-uR) */
        mulsd   128(%rsp), %xmm2          /* rhoR uR */
        mulsd   %xmm0, %xmm2
        movsd   64(%rsp), %xmm4           /* rhoL */
        movsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5              /* rhoL(SL-uL) */
        movsd   %xmm4, %xmm6
        mulsd   72(%rsp), %xmm6           /* rhoL uL */
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm2
        addsd   96(%rsp), %xmm2           /* + pL */
        subsd   152(%rsp), %xmm2          /* - pR */
        subsd   %xmm5, %xmm3
        divsd   %xmm3, %xmm2              /* qs */
        movsd   %xmm2, 432(%rsp)
        /* ps = rhoL(SL-uL)(qs-uL) + pL */
        movsd   %xmm2, %xmm0
        subsd   72(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   96(%rsp), %xmm0
        movsd   %xmm0, 440(%rsp)

        comisd  .LC_zero(%rip), %xmm2
        jae     .LstarL
        jmp     .LstarR

.Lhll:
        movsd   416(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        ja      .LfluxFL                  /* SL > 0 */
        movsd   424(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jb      .LfluxFR                  /* SR < 0 */
        movsd   424(%rsp), %xmm1          /* SR */
        movsd   416(%rsp), %xmm3          /* SL */
        movsd   %xmm1, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm1, %xmm5
        subsd   %xmm3, %xmm5
        xorl    %ecx, %ecx
.Lhllv:
        movsd   336(%rsp,%rcx,8), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   376(%rsp,%rcx,8), %xmm2
        mulsd   %xmm3, %xmm2
        subsd   %xmm2, %xmm0
        movsd   296(%rsp,%rcx,8), %xmm2
        subsd   256(%rsp,%rcx,8), %xmm2
        mulsd   %xmm4, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, (%r10,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lhllv
        jmp     .Lvisc

.LstarL:
        movsd   416(%rsp), %xmm15         /* S = SL */
        movsd   %xmm15, %xmm0
        subsd   432(%rsp), %xmm0          /* S - qs */
        movsd   %xmm0, 488(%rsp)
        movsd   %xmm15, %xmm1
        subsd   72(%rsp), %xmm1           /* S - uL */
        divsd   %xmm0, %xmm1              /* r */
        movsd   %xmm1, 480(%rsp)
        movsd   64(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        subsd   256(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   336(%rsp), %xmm2
        movsd   %xmm2, 0(%r10)
        movsd   64(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   432(%rsp), %xmm2
        subsd   264(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   344(%rsp), %xmm2
        movsd   %xmm2, 8(%r10)
        movsd   64(%rsp), %xmm2
        mulsd   80(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        subsd   272(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   352(%rsp), %xmm2
        movsd   %xmm2, 16(%r10)
        movsd   64(%rsp), %xmm2
        mulsd   88(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        subsd   280(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   360(%rsp), %xmm2
        movsd   %xmm2, 24(%r10)
        movsd   456(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   440(%rsp), %xmm3
        mulsd   432(%rsp), %xmm3
        movsd   96(%rsp), %xmm4
        mulsd   72(%rsp), %xmm4
        subsd   %xmm4, %xmm3
        divsd   488(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        subsd   288(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   368(%rsp), %xmm2
        movsd   %xmm2, 32(%r10)
        jmp     .Lvisc

.LstarR:
        movsd   424(%rsp), %xmm15         /* S = SR */
        movsd   %xmm15, %xmm0
        subsd   432(%rsp), %xmm0
        movsd   %xmm0, 488(%rsp)
        movsd   %xmm15, %xmm1
        subsd   128(%rsp), %xmm1          /* S - uR */
        divsd   %xmm0, %xmm1
        movsd   %xmm1, 480(%rsp)
        movsd   120(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        subsd   296(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   376(%rsp), %xmm2
        movsd   %xmm2, 0(%r10)
        movsd   120(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   432(%rsp), %xmm2
        subsd   304(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   384(%rsp), %xmm2
        movsd   %xmm2, 8(%r10)
        movsd   120(%rsp), %xmm2
        mulsd   136(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        subsd   312(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   392(%rsp), %xmm2
        movsd   %xmm2, 16(%r10)
        movsd   120(%rsp), %xmm2
        mulsd   144(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        subsd   320(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   400(%rsp), %xmm2
        movsd   %xmm2, 24(%r10)
        movsd   472(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   440(%rsp), %xmm3
        mulsd   432(%rsp), %xmm3
        movsd   152(%rsp), %xmm4
        mulsd   128(%rsp), %xmm4
        subsd   %xmm4, %xmm3
        divsd   488(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        subsd   328(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   408(%rsp), %xmm2
        movsd   %xmm2, 32(%r10)
        jmp     .Lvisc

.LfluxFL:
        movsd   336(%rsp), %xmm0
        movsd   %xmm0, 0(%r10)
        movsd   344(%rsp), %xmm0
        movsd   %xmm0, 8(%r10)
        movsd   352(%rsp), %xmm0
        movsd   %xmm0, 16(%r10)
        movsd   360(%rsp), %xmm0
        movsd   %xmm0, 24(%r10)
        movsd   368(%rsp), %xmm0
        movsd   %xmm0, 32(%r10)
        jmp     .Lvisc

.LfluxFR:
        movsd   376(%rsp), %xmm0
        movsd   %xmm0, 0(%r10)
        movsd   384(%rsp), %xmm0
        movsd   %xmm0, 8(%r10)
        movsd   392(%rsp), %xmm0
        movsd   %xmm0, 16(%r10)
        movsd   400(%rsp), %xmm0
        movsd   %xmm0, 24(%r10)
        movsd   408(%rsp), %xmm0
        movsd   %xmm0, 32(%r10)
        jmp     .Lvisc

.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r10)
        movsd   %xmm0, 8(%r10)
        movsd   %xmm0, 16(%r10)
        movsd   %xmm0, 24(%r10)
        movsd   %xmm0, 32(%r10)

        /* ============ 4. viscosity ============ */
.Lvisc:
        movsd   -48(%r11), %xmm0         /* uA (cell f-1) */
        subsd   8(%r11), %xmm0
        maxsd   .LC_zero(%rip), %xmm0
        mulsd   16(%rsp), %xmm0          /* nu */
        movsd   %xmm0, 488(%rsp)

        /* U_A */
        movsd   -56(%r11), %xmm1
        movsd   -48(%r11), %xmm2
        movsd   -40(%r11), %xmm3
        movsd   -32(%r11), %xmm4
        movsd   -8(%r11), %xmm5
        movsd   %xmm1, 256(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, 264(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, 272(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm4, %xmm6
        movsd   %xmm6, 280(%rsp)
        movsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   .LC_half(%rip), %xmm6
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 288(%rsp)

        /* U_B */
        movsd   (%r11), %xmm1
        movsd   8(%r11), %xmm2
        movsd   16(%r11), %xmm3
        movsd   24(%r11), %xmm4
        movsd   48(%r11), %xmm5
        movsd   %xmm1, 296(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, 304(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, 312(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm4, %xmm6
        movsd   %xmm6, 320(%rsp)
        movsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   .LC_half(%rip), %xmm6
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 328(%rsp)

        movsd   488(%rsp), %xmm8
        xorl    %ecx, %ecx
.Lviscv:
        movsd   256(%rsp,%rcx,8), %xmm0
        subsd   296(%rsp,%rcx,8), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   (%r10,%rcx,8), %xmm0
        movsd   %xmm0, (%r10,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lviscv

        /* ---- next cell save R[c] -> Lst for next face ---- */
.Lnext:
        movq    176(%rsp), %rax
        movq    %rax, 64(%rsp)
        movq    184(%rsp), %rax
        movq    %rax, 72(%rsp)
        movq    192(%rsp), %rax
        movq    %rax, 80(%rsp)
        movq    200(%rsp), %rax
        movq    %rax, 88(%rsp)
        movq    208(%rsp), %rax
        movq    %rax, 96(%rsp)
        movq    216(%rsp), %rax
        movq    %rax, 104(%rsp)
        movq    224(%rsp), %rax
        movq    %rax, 112(%rsp)
        incq    %r9
        addq    $56, %r11

.Ltest:
        cmpq    0(%rsp), %r9
        jle     .Lcell

        addq    $512, %rsp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .p2align 4
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_zero:
        .double 0.0
.LC_one:
        .double 1.0
.LC_half:
        .double 0.5
.LC_01:
        .double 0.1
.LC_085:
        .double 0.85
.LC_075:
        .double 0.75
.LC_quart:
        .double 0.25
.LC_13_12:
        .double 1.0833333333333333
.LC_5:
        .double 5.0
.LC_6:
        .double 6.0
.LC_7:
        .double 7.0
.LC_11:
        .double 11.0
.LC_w03:
        .double 0.3
.LC_w06:
        .double 0.6
.LC_1e36:
        .double 1e-36
.LC_1e99:
        .double 1e-99
