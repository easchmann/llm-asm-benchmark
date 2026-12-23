/*  spark_faceflux  --  x86-64 / GNU assembler / AT&T syntax
 *  void spark_faceflux(long n, const double *q, const long *shock,
 *                      long hybrid, double tiny, double smalldens,
 *                      double smallpres, double cvisc, double *flux);
 *
 *  q : n+8 cells (-4 .. n+3), 7 doubles per cell
 *      0:rho 1:u 2:v 3:w 4:p 5:gamma 6:re   -> cell i at q + 56*(i+4)
 *  shock : shock[i+1] for cell i (i = -1 .. n)
 *  flux  : 5*(n+1) doubles, flux[5*f+v], f = 0..n
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $640, %rsp

        movq    %rdi, %r12              /* n                       */
        leaq    224(%rsi), %r13         /* q + 56*4  (cell 0 base) */
        leaq    8(%rdx), %r14           /* shock base for cell i   */
        movq    %r8, %r15               /* flux                    */
        movq    %rcx, %rbx              /* hybrid                  */
        movsd   %xmm0, 192(%rsp)        /* tiny                    */
        movsd   %xmm1, 200(%rsp)        /* smalldens               */
        movsd   %xmm2, 208(%rsp)        /* smallpres               */
        movsd   %xmm3, 216(%rsp)        /* cvisc                   */

        movq    $-1, %r11               /* cell counter c          */

/* ------------------------------------------------------------------ */
.Lcell:
        imulq   $56, %r11, %r10         /* cp = base of cell c */
        addq    %r13, %r10
        movq    %r10, 224(%rsp)

/* ---------- 1. flattening coefficient ---------------------------- */
        movsd   .Lone(%rip), %xmm7      /* m = 1 */
        movq    $-56, %r9               /* j = c-1 .. c+1  (offsets) */
.Lflatj:
        movsd   88(%r10,%r9), %xmm0     /* p[j+1] */
        subsd  -24(%r10,%r9), %xmm0     /* - p[j-1] */
        andpd   .Labs(%rip), %xmm0      /* d1 */
        movsd   144(%r10,%r9), %xmm1    /* p[j+2] */
        subsd  -80(%r10,%r9), %xmm1     /* - p[j-2] */
        andpd   .Labs(%rip), %xmm1      /* d2 */
        movsd   40(%r10,%r9), %xmm2     /* gamma[j] */
        mulsd   32(%r10,%r9), %xmm2     /* * p[j] */
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3            /* z = d1/(gamma*p) */
        maxsd   .Leps99(%rip), %xmm1    /* max(d2,1e-99) */
        divsd   %xmm1, %xmm0            /* beta */

        movsd   .Lc085(%rip), %xmm4
        subsd   %xmm0, %xmm4            /* 0.85 - beta */
        movsd   .Lc085(%rip), %xmm5
        subsd   .Lc075(%rip), %xmm5     /* 0.85 - 0.75 */
        divsd   %xmm5, %xmm4
        minsd   .Lone(%rip), %xmm4
        maxsd   .Lzero(%rip), %xmm4     /* g */

        movsd   64(%r10,%r9), %xmm5     /* u[j+1] */
        ucomisd -48(%r10,%r9), %xmm5    /*  ? u[j-1] */
        jae     .Lflat_g1
        /* compressive */
        movsd   .Lc075(%rip), %xmm5
        subsd   %xmm3, %xmm5            /* 0.75 - z */
        movsd   .Lc075(%rip), %xmm6
        subsd   .Lc025(%rip), %xmm6     /* 0.75 - 0.25 */
        divsd   %xmm6, %xmm5
        minsd   .Lone(%rip), %xmm5
        maxsd   .Lzero(%rip), %xmm5
        maxsd   %xmm5, %xmm4
        jmp     .Lflat_jend
.Lflat_g1:
        movsd   .Lone(%rip), %xmm4
.Lflat_jend:
        minsd   %xmm4, %xmm7
        addq    $56, %r9
        cmpq    $56, %r9
        jle     .Lflatj
        movsd   %xmm7, 232(%rsp)        /* flat[c] */

/* ---------- 2. WENO5 face states --------------------------------- */
        xorq    %rdx, %rdx              /* 8*k */
.Lkloop:
        movsd   -112(%r10,%rdx), %xmm0  /* s0 */
        movsd   -56(%r10,%rdx),  %xmm1  /* s1 */
        movsd   (%r10,%rdx),     %xmm2  /* s2 */
        movsd   56(%r10,%rdx),   %xmm3  /* s3 */
        movsd   112(%r10,%rdx),  %xmm4  /* s4 */

        /* b1 */
        movapd  %xmm0, %xmm5
        addsd   %xmm2, %xmm5
        movsd   .Ltwo(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        mulsd   %xmm5, %xmm5
        movsd   .Lb1312(%rip), %xmm6
        mulsd   %xmm5, %xmm6
        movapd  %xmm0, %xmm5
        movsd   .Lfour(%rip), %xmm7
        mulsd   %xmm1, %xmm7
        subsd   %xmm7, %xmm5
        movsd   .Lthree(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lqtr(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 544(%rsp)        /* b1 */

        /* b2 */
        movapd  %xmm1, %xmm5
        addsd   %xmm3, %xmm5
        movsd   .Ltwo(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        subsd   %xmm6, %xmm5
        mulsd   %xmm5, %xmm5
        movsd   .Lb1312(%rip), %xmm6
        mulsd   %xmm5, %xmm6
        movapd  %xmm1, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lqtr(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 552(%rsp)        /* b2 */

        /* b3 */
        movapd  %xmm2, %xmm5
        addsd   %xmm4, %xmm5
        movsd   .Ltwo(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5
        mulsd   %xmm5, %xmm5
        movsd   .Lb1312(%rip), %xmm6
        mulsd   %xmm5, %xmm6
        movsd   .Lthree(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .Lfour(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lqtr(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 560(%rsp)        /* b3 */

        /* tau = |b1-b3| */
        movsd   544(%rsp), %xmm5
        subsd   %xmm6, %xmm5
        andpd   .Labs(%rip), %xmm5
        movsd   %xmm5, 568(%rsp)

        /* ck = 1 + tau/(bk+1e-36) */
        movsd   544(%rsp), %xmm0
        addsd   .Leps36(%rip), %xmm0
        movsd   568(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   .Lone(%rip), %xmm1
        movsd   %xmm1, 576(%rsp)        /* c1 */
        movsd   552(%rsp), %xmm0
        addsd   .Leps36(%rip), %xmm0
        movsd   568(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   .Lone(%rip), %xmm1
        movsd   %xmm1, 584(%rsp)        /* c2 */
        movsd   560(%rsp), %xmm0
        addsd   .Leps36(%rip), %xmm0
        movsd   568(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   .Lone(%rip), %xmm1
        movsd   %xmm1, 592(%rsp)        /* c3 */

        /* right weights: d = (0.1, 0.6, 0.3) */
        movsd   .Lc010(%rip), %xmm0
        mulsd   576(%rsp), %xmm0
        movsd   .Lc060(%rip), %xmm1
        mulsd   584(%rsp), %xmm1
        movsd   .Lc030(%rip), %xmm2
        mulsd   592(%rsp), %xmm2
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3            /* a1+a2+a3 */
        divsd   %xmm3, %xmm0
        divsd   %xmm3, %xmm1
        divsd   %xmm3, %xmm2
        movapd  %xmm0, %xmm8            /* w1 */
        movapd  %xmm1, %xmm9            /* w2 */
        movapd  %xmm2, %xmm10           /* w3 */

        movsd   -112(%r10,%rdx), %xmm0
        movsd   -56(%r10,%rdx),  %xmm1
        movsd   (%r10,%rdx),     %xmm2
        movsd   56(%r10,%rdx),   %xmm3
        movsd   112(%r10,%rdx),  %xmm4

        /* right stencil value */
        movsd   .Ltwo(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   .Lseven(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   .Lleven(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5            /* 2s0-7s1+11s2 */
        mulsd   %xmm8, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movapd  %xmm5, %xmm7

        movsd   .Lfive(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        subsd   %xmm1, %xmm5
        movsd   .Ltwo(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5            /* -s1+5s2+2s3 */
        mulsd   %xmm9, %xmm5
        divsd   .Lsix(%rip), %xmm5
        addsd   %xmm5, %xmm7

        movsd   .Ltwo(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .Lfive(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5            /* 2s2+5s3-s4 */
        mulsd   %xmm10, %xmm5
        divsd   .Lsix(%rip), %xmm5
        addsd   %xmm5, %xmm7            /* r */

        /* r = flat*r + (1-flat)*s2 */
        movsd   232(%rsp), %xmm5
        movapd  %xmm7, %xmm6
        mulsd   %xmm5, %xmm6
        movsd   .Lone(%rip), %xmm3
        subsd   %xmm5, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   %xmm3, %xmm6
        movsd   %xmm6, 600(%rsp)

        /* left weights: d = (0.3, 0.6, 0.1) */
        movsd   .Lc030(%rip), %xmm0
        mulsd   576(%rsp), %xmm0
        movsd   .Lc060(%rip), %xmm1
        mulsd   584(%rsp), %xmm1
        movsd   .Lc010(%rip), %xmm2
        mulsd   592(%rsp), %xmm2
        movapd  %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm3, %xmm0
        divsd   %xmm3, %xmm1
        divsd   %xmm3, %xmm2
        movapd  %xmm0, %xmm8
        movapd  %xmm1, %xmm9
        movapd  %xmm2, %xmm10

        movsd   -112(%r10,%rdx), %xmm0
        movsd   -56(%r10,%rdx),  %xmm1
        movsd   (%r10,%rdx),     %xmm2
        movsd   56(%r10,%rdx),   %xmm3
        movsd   112(%r10,%rdx),  %xmm4

        movsd   .Lfive(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        subsd   %xmm0, %xmm5
        movsd   .Ltwo(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5            /* -s0+5s1+2s2 */
        mulsd   %xmm8, %xmm5
        divsd   .Lsix(%rip), %xmm5
        movapd  %xmm5, %xmm7

        movsd   .Ltwo(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   .Lfive(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5            /* 2s1+5s2-s3 */
        mulsd   %xmm9, %xmm5
        divsd   .Lsix(%rip), %xmm5
        addsd   %xmm5, %xmm7

        movsd   .Lleven(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   .Lseven(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5
        movsd   .Ltwo(%rip), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5            /* 11s2-7s3+2s4 */
        mulsd   %xmm10, %xmm5
        divsd   .Lsix(%rip), %xmm5
        addsd   %xmm5, %xmm7            /* l */

        /* l = flat*l + (1-flat)*s2 */
        movsd   232(%rsp), %xmm5
        movapd  %xmm7, %xmm6
        mulsd   %xmm5, %xmm6
        movsd   .Lone(%rip), %xmm3
        subsd   %xmm5, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   %xmm3, %xmm6            /* l_new */

        /* monotonicity: if (r-s2)*(s2-l) <= 0 -> r = l = s2 */
        movsd   600(%rsp), %xmm0
        subsd   %xmm2, %xmm0
        movapd  %xmm2, %xmm1
        subsd   %xmm6, %xmm1
        mulsd   %xmm1, %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        ja      .Lmono_ok
        movapd  %xmm2, %xmm6
        movsd   %xmm2, 600(%rsp)
.Lmono_ok:
        movsd   600(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp,%rdx)    /* right[c][k] */
        movsd   %xmm6, (%rsp,%rdx)      /* left[c][k]  */

        addq    $8, %rdx
        cmpq    $48, %rdx
        jle     .Lkloop

        /* floor of density / pressure on both face states */
        movsd   (%rsp), %xmm0
        maxsd   200(%rsp), %xmm0
        movsd   %xmm0, (%rsp)
        movsd   32(%rsp), %xmm0
        maxsd   208(%rsp), %xmm0
        movsd   %xmm0, 32(%rsp)
        movsd   64(%rsp), %xmm0
        maxsd   200(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp)
        movsd   96(%rsp), %xmm0
        maxsd   208(%rsp), %xmm0
        movsd   %xmm0, 96(%rsp)

/* ---------- 3. Riemann flux at face f = c ------------------------ */
        testq   %r11, %r11
        js      .Ladvance               /* c = -1 : nothing to store */

        /* guard : any of rho/rho/p/p in (0,tiny) -> zero flux */
        xorl    %esi, %esi
        CHKSM   128(%rsp)               /* rho_L */
        CHKSM   (%rsp)                  /* rho_R */
        CHKSM   160(%rsp)               /* p_L   */
        CHKSM   32(%rsp)                /* p_R   */
        testl   %esi, %esi
        jnz     .Lzero_flux

        MAKESIDE 128, 288, 384, 480     /* left  state */
        MAKESIDE 0,   336, 432, 488     /* right state */

        /* SL, SR */
        movsd   136(%rsp), %xmm0
        subsd   480(%rsp), %xmm0
        movsd   8(%rsp), %xmm1
        subsd   488(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 496(%rsp)        /* SL */
        movsd   136(%rsp), %xmm2
        addsd   480(%rsp), %xmm2
        movsd   8(%rsp), %xmm3
        addsd   488(%rsp), %xmm3
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, 504(%rsp)        /* SR */

        testq   %rbx, %rbx
        jz      .Lnot_hybrid
        movq    -8(%r14,%r11,8), %rax   /* shock of cell f-1 */
        orq     (%r14,%r11,8), %rax     /* shock of cell f   */
        je      .Lnot_hybrid

        /* hybrid HLL selection */
        xorpd   %xmm1, %xmm1
        movsd   496(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        ja      .Luse_FL                /* SL > 0 */
        movsd   504(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jb      .Luse_FR                /* SR < 0 */
        jmp     .Lhll

.Lnot_hybrid:
        xorpd   %xmm1, %xmm1
        movsd   496(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jae     .Luse_FL                /* SL >= 0 */
        /* HLLC type solution */
        movsd   504(%rsp), %xmm0        /* SR */
        subsd   344(%rsp), %xmm0        /* SR - u_R */
        movsd   496(%rsp), %xmm1        /* SL */
        subsd   296(%rsp), %xmm1        /* SL - u_L */
        movsd   344(%rsp), %xmm2        /* rho_R*u_R */
        mulsd   %xmm0, %xmm2
        movsd   296(%rsp), %xmm3        /* rho_L*u_L */
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        addsd   160(%rsp), %xmm2        /* + p_L */
        subsd   32(%rsp), %xmm2         /* - p_R */
        movsd   336(%rsp), %xmm3        /* rho_R */
        mulsd   %xmm0, %xmm3
        movsd   288(%rsp), %xmm4        /* rho_L */
        mulsd   %xmm1, %xmm4
        subsd   %xmm4, %xmm3
        divsd   %xmm3, %xmm2            /* qs */
        movsd   %xmm2, 512(%rsp)
        /* ps */
        movsd   288(%rsp), %xmm3
        mulsd   %xmm1, %xmm3
        movapd  %xmm2, %xmm4
        subsd   296(%rsp), %xmm4
        mulsd   %xmm4, %xmm3
        addsd   160(%rsp), %xmm3
        movsd   %xmm3, 520(%rsp)        /* ps */

        xorpd   %xmm0, %xmm0
        ucomisd %xmm2, %xmm0            /* 0 ? qs */
        jbe     .LqL                    /* qs >= 0 -> K = L */
        movsd   504(%rsp), %xmm3
        ucomisd %xmm0, %xmm3            /* SR ? 0 */
        jae     .LqR                    /* SR >= 0 -> K = R */
        jmp     .Luse_FR

.LqL:
        movsd   496(%rsp), %xmm0        /* S = SL */
        movsd   %xmm0, 528(%rsp)
        subsd   512(%rsp), %xmm0
        movsd   %xmm0, 536(%rsp)        /* d */
        HLLCK   128, 288, 384
        jmp     .Lstore
.LqR:
        movsd   504(%rsp), %xmm0        /* S = SR */
        movsd   %xmm0, 528(%rsp)
        subsd   512(%rsp), %xmm0
        movsd   %xmm0, 536(%rsp)
        HLLCK   0, 336, 432
        jmp     .Lstore

.Lhll:
        movsd   504(%rsp), %xmm14
        subsd   496(%rsp), %xmm14       /* SR - SL */
        movsd   504(%rsp), %xmm15
        mulsd   496(%rsp), %xmm15       /* SR*SL   */
        HLLFIVE 384, 432, 288, 336, 240
        jmp     .Lstore

.Luse_FL:
        movsd   384(%rsp), %xmm0
        movsd   %xmm0, 240(%rsp)
        movsd   392(%rsp), %xmm0
        movsd   %xmm0, 248(%rsp)
        movsd   400(%rsp), %xmm0
        movsd   %xmm0, 256(%rsp)
        movsd   408(%rsp), %xmm0
        movsd   %xmm0, 264(%rsp)
        movsd   416(%rsp), %xmm0
        movsd   %xmm0, 272(%rsp)
        jmp     .Lstore

.Luse_FR:
        movsd   432(%rsp), %xmm0
        movsd   %xmm0, 240(%rsp)
        movsd   440(%rsp), %xmm0
        movsd   %xmm0, 248(%rsp)
        movsd   448(%rsp), %xmm0
        movsd   %xmm0, 256(%rsp)
        movsd   456(%rsp), %xmm0
        movsd   %xmm0, 264(%rsp)
        movsd   464(%rsp), %xmm0
        movsd   %xmm0, 272(%rsp)
        jmp     .Lstore

.Lzero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 240(%rsp)
        movsd   %xmm0, 248(%rsp)
        movsd   %xmm0, 256(%rsp)
        movsd   %xmm0, 264(%rsp)
        movsd   %xmm0, 272(%rsp)
        jmp     .Lstore

/* ---------- 4. artificial viscosity and store --------------------- */
.Lstore:
        /* nu = cvisc * max(u_A - u_B, 0)  (A = cell f-1, B = cell f) */
        movsd   216(%rsp), %xmm0
        movsd   -48(%r10), %xmm1        /* u_A */
        subsd   8(%r10), %xmm1          /* u_A - u_B */
        xorpd   %xmm2, %xmm2
        maxsd   %xmm2, %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 544(%rsp)        /* nu */

        leaq    -56(%r10), %rdi         /* A pointer */
        movq    %r10, %rsi              /* B pointer */

        movsd   (%rdi), %xmm0
        subsd   (%rsi), %xmm0
        mulsd   544(%rsp), %xmm0
        movsd   %xmm0, 552(%rsp)

        movsd   (%rdi), %xmm0
        mulsd   8(%rdi), %xmm0
        movsd   (%rsi), %xmm1
        mulsd   8(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   544(%rsp), %xmm0
        movsd   %xmm0, 560(%rsp)

        movsd   (%rdi), %xmm0
        mulsd   16(%rdi), %xmm0
        movsd   (%rsi), %xmm1
        mulsd   16(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   544(%rsp), %xmm0
        movsd   %xmm0, 568(%rsp)

        movsd   (%rdi), %xmm0
        mulsd   24(%rdi), %xmm0
        movsd   (%rsi), %xmm1
        mulsd   24(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   544(%rsp), %xmm0
        movsd   %xmm0, 576(%rsp)

        movsd   8(%rdi), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rdi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rdi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%rdi), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   48(%rdi), %xmm0
        movsd   8(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rsi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rsi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   (%rsi), %xmm2
        mulsd   .Lhalf(%rip), %xmm2
        addsd   48(%rsi), %xmm2
        subsd   %xmm2, %xmm0
        mulsd   544(%rsp), %xmm0
        movsd   %xmm0, 584(%rsp)

        /* flux[5*f+v] = F + nu*(C_A - C_B) */
        imulq   $40, %r11, %r9
        addq    %r15, %r9
        movsd   240(%rsp), %xmm0
        addsd   552(%rsp), %xmm0
        movsd   %xmm0, (%r9)
        movsd   248(%rsp), %xmm0
        addsd   560(%rsp), %xmm0
        movsd   %xmm0, 8(%r9)
        movsd   256(%rsp), %xmm0
        addsd   568(%rsp), %xmm0
        movsd   %xmm0, 16(%r9)
        movsd   264(%rsp), %xmm0
        addsd   576(%rsp), %xmm0
        movsd   %xmm0, 24(%r9)
        movsd   272(%rsp), %xmm0
        addsd   584(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)

/* ---------- advance to the next cell ----------------------------- */
.Ladvance:
        xorl    %eax, %eax
.Lcpy:
        movsd   64(%rsp,%rax), %xmm0
        movsd   %xmm0, 128(%rsp,%rax)
        addq    $8, %rax
        cmpq    $56, %rax
        jb      .Lcpy

        incq    %r11
        cmpq    %r12, %r11
        jle     .Lcell

        addq    $640, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

/* ---------------- helper macros ---------------------------------- */
        .macro  CHKSM addr
        movsd   \addr, %xmm0
        ucomisd 192(%rsp), %xmm0        /* v ? tiny */
        jae     1f
        pxor    %xmm1, %xmm1
        ucomisd %xmm0, %xmm1            /* 0 ? v */
        jae     1f
        movl    $1, %esi
1:
        .endm

        .macro  MAKESIDE S, U, F, C
        movsd   \S(%rsp), %xmm0         /* rho   */
        movsd   \S+8(%rsp), %xmm1       /* u     */
        movsd   \S+16(%rsp), %xmm2      /* v     */
        movsd   \S+24(%rsp), %xmm3      /* w     */
        movsd   \S+32(%rsp), %xmm4      /* p     */
        movsd   \S+40(%rsp), %xmm5      /* gamma */
        movsd   \S+48(%rsp), %xmm6      /* re    */
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7
        movsd   %xmm7, \C(%rsp)         /* c_K   */
        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm2, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   .Lhalf(%rip), %xmm7
        addsd   %xmm6, %xmm7            /* E     */
        movsd   %xmm0, \U(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, \U+8(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, \U+16(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, \U+24(%rsp)
        movsd   %xmm7, \U+32(%rsp)
        movsd   \U+8(%rsp), %xmm8       /* rho*u */
        movsd   %xmm8, \F(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm4, %xmm9
        movsd   %xmm9, \F+8(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, \F+16(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, \F+24(%rsp)
        movapd  %xmm7, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, \F+32(%rsp)
        .endm

        .macro  HLLFIVE FL, FR, ULa, URa, OUT
        movsd   \FL(%rsp), %xmm0
        mulsd   504(%rsp), %xmm0
        movsd   \FR(%rsp), %xmm1
        mulsd   496(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   \URa(%rsp), %xmm2
        subsd   \ULa(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm14, %xmm0
        movsd   %xmm0, \OUT(%rsp)
        .endm

        .macro  HLLCK S, U, F
        movsd   528(%rsp), %xmm0
        subsd   \S+8(%rsp), %xmm0       /* S - u_K */
        divsd   536(%rsp), %xmm0        /* t = (S-u_K)/d */
        movsd   \S(%rsp), %xmm1
        mulsd   %xmm0, %xmm1            /* Us0 */
        movapd  %xmm1, %xmm2
        mulsd   512(%rsp), %xmm2        /* Us1 */
        movapd  %xmm1, %xmm3
        mulsd   \S+16(%rsp), %xmm3      /* Us2 */
        movapd  %xmm1, %xmm4
        mulsd   \S+24(%rsp), %xmm4      /* Us3 */
        movsd   \U+32(%rsp), %xmm5
        mulsd   %xmm0, %xmm5            /* E_K * t */
        movsd   520(%rsp), %xmm6
        mulsd   512(%rsp), %xmm6        /* ps*qs */
        movsd   \S+32(%rsp), %xmm7
        mulsd   \S+8(%rsp), %xmm7       /* p_K*u_K */
        subsd   %xmm7, %xmm6
        divsd   536(%rsp), %xmm6
        addsd   %xmm6, %xmm5            /* Us4 */
        movsd   \F(%rsp), %xmm6
        subsd   \U(%rsp), %xmm1
        mulsd   528(%rsp), %xmm1
        addsd   %xmm1, %xmm6
        movsd   %xmm6, 240(%rsp)
        movsd   \F+8(%rsp), %xmm6
        subsd   \U+8(%rsp), %xmm2
        mulsd   528(%rsp), %xmm2
        addsd   %xmm2, %xmm6
        movsd   %xmm6, 248(%rsp)
        movsd   \F+16(%rsp), %xmm6
        subsd   \U+16(%rsp), %xmm3
        mulsd   528(%rsp), %xmm3
        addsd   %xmm3, %xmm6
        movsd   %xmm6, 256(%rsp)
        movsd   \F+24(%rsp), %xmm6
        subsd   \U+24(%rsp), %xmm4
        mulsd   528(%rsp), %xmm4
        addsd   %xmm4, %xmm6
        movsd   %xmm6, 264(%rsp)
        movsd   \F+32(%rsp), %xmm6
        subsd   \U+32(%rsp), %xmm5
        mulsd   528(%rsp), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 272(%rsp)
        .endm

        .section .rodata
        .align 16
.Labs:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .align 8
.Lzero: .double 0.0
.Lone:  .double 1.0
.Lhalf: .double 0.5
.Lqtr:  .double 0.25
.Ltwo:  .double 2.0
.Lthree:.double 3.0
.Lfour: .double 4.0
.Lfive: .double 5.0
.Lsix:  .double 6.0
.Lseven:.double 7.0
.Lleven:.double 11.0
.Lb1312:.double 1.0833333333333333
.Leps36:.double 1e-36
.Leps99:.double 1e-99
.Lc010: .double 0.1
.Lc025: .double 0.25
.Lc030: .double 0.3
.Lc060: .double 0.6
.Lc075: .double 0.75
.Lc085: .double 0.85

        .section .note.GNU-stack,"",@progbits
