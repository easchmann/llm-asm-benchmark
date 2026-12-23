/*  spark_faceflux  --  x86-64, GNU assembler (AT&T), System V ABI
 *
 *  void spark_faceflux(long n, const double *q, const long *shock,
 *                      long hybrid, double tiny, double smalldens,
 *                      double smallpres, double cvisc, double *flux);
 *
 *  q      : n+8 cells (-4 .. n+3), 7 doubles per cell
 *           0:rho 1:u 2:v 3:w 4:p 5:gamma 6:re  ->  cell i at q + 56*(i+4)
 *  shock  : shock[i+1] for cell i  (i = -1 .. n)
 *  flux   : 5*(n+1) doubles, flux[5*f+v], f = 0..n
 *
 *  Stack frame (640 bytes):
 *       0 ..  55  : left[c]   (7 doubles, R state of face c)
 *      64 .. 119  : right[c]  (7 doubles)
 *     128 .. 183  : right[c-1] (7 doubles, L state of face c)
 *     192 : tiny       200 : smalldens   208 : smallpres   216 : cvisc
 *     232 : flat[c]
 *     240 .. 279 : F      288..327 : U_L   336..375 : U_R
 *     384 .. 423 : F_L    432..471 : F_R
 *     480 : c_L   488 : c_R   496 : SL   504 : SR
 *     512 : qs    520 : ps    528 : S    536 : d
 *     544..632 : scratch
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

        movq    %rdi, %r12              /* n                          */
        leaq    224(%rsi), %r13         /* base address of cell 0     */
        leaq    8(%rdx), %r14           /* shock[i] at (%r14,i,8)     */
        movq    %r8, %r15               /* flux                       */
        movq    %rcx, %rbx              /* hybrid                     */
        movsd   %xmm0, 192(%rsp)        /* tiny                       */
        movsd   %xmm1, 200(%rsp)        /* smalldens                  */
        movsd   %xmm2, 208(%rsp)        /* smallpres                  */
        movsd   %xmm3, 216(%rsp)        /* cvisc                      */

        movq    $-1, %r11               /* cell counter c = -1 .. n   */

/* ===================== main loop over cells ====================== */
.Lcell:
        imulq   $56, %r11, %r10
        addq    %r13, %r10              /* %r10 = &cell c             */

/* ------------------- 1. flattening coefficient ------------------ */
        movsd   .Lone(%rip), %xmm7      /* m = 1                      */
        movq    $-56, %r9               /* j = c-1, c, c+1  (offsets) */
.Lflatj:
        movsd   88(%r10,%r9), %xmm0     /* p[j+1]                     */
        subsd   -24(%r10,%r9), %xmm0    /* - p[j-1]                   */
        andpd   .Labs(%rip), %xmm0      /* d1                         */
        movsd   144(%r10,%r9), %xmm1    /* p[j+2]                     */
        subsd   -80(%r10,%r9), %xmm1    /* - p[j-2]                   */
        andpd   .Labs(%rip), %xmm1      /* d2                         */
        movsd   40(%r10,%r9), %xmm2     /* gamma[j]                   */
        mulsd   32(%r10,%r9), %xmm2     /* * p[j]                     */
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3            /* z = d1/(gamma*p)           */
        maxsd   .Leps99(%rip), %xmm1    /* max(d2,1e-99)              */
        divsd   %xmm1, %xmm0            /* beta                       */

        movsd   .Lc085(%rip), %xmm4
        subsd   %xmm0, %xmm4            /* 0.85 - beta                */
        movsd   .Lc085(%rip), %xmm5
        subsd   .Lc075(%rip), %xmm5     /* 0.85 - 0.75                */
        divsd   %xmm5, %xmm4
        minsd   .Lone(%rip), %xmm4
        maxsd   .Lzero(%rip), %xmm4     /* g                          */

        movsd   64(%r10,%r9), %xmm5     /* u[j+1]                     */
        ucomisd -48(%r10,%r9), %xmm5    /* ? u[j-1]                   */
        jae     .Lflat_g1
        /* compressive branch */
        movsd   .Lc075(%rip), %xmm5
        subsd   %xmm3, %xmm5            /* 0.75 - z                   */
        movsd   .Lc075(%rip), %xmm6
        subsd   .Lc025(%rip), %xmm6     /* 0.75 - 0.25                */
        divsd   %xmm6, %xmm5
        minsd   .Lone(%rip), %xmm5
        maxsd   .Lzero(%rip), %xmm5
        maxsd   %xmm5, %xmm4            /* g = max(g, ...)            */
        jmp     .Lflat_jend
.Lflat_g1:
        movsd   .Lone(%rip), %xmm4
.Lflat_jend:
        minsd   %xmm4, %xmm7            /* m = min(m,g)               */
        addq    $56, %r9
        cmpq    $56, %r9
        jle     .Lflatj
        movsd   %xmm7, 232(%rsp)        /* flat[c]                    */

/* ------------------- 2. WENO5 face states ----------------------- */
        xorq    %rdx, %rdx              /* 8*k                        */
.Lkloop:
        movsd   -112(%r10,%rdx), %xmm0  /* s0                         */
        movsd   -56(%r10,%rdx),  %xmm1  /* s1                         */
        movsd   (%r10,%rdx),     %xmm2  /* s2                         */
        movsd   56(%r10,%rdx),   %xmm3  /* s3                         */
        movsd   112(%r10,%rdx),  %xmm4  /* s4                         */

        /* ---- b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 ---- */
        movsd   .Ltwo(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        movsd   .Lb1312(%rip), %xmm5
        mulsd   %xmm6, %xmm5
        movsd   .Lfour(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        movapd  %xmm0, %xmm7
        subsd   %xmm6, %xmm7
        movsd   .Lthree(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lqtr(%rip), %xmm7
        addsd   %xmm7, %xmm5
        movsd   %xmm5, 544(%rsp)        /* b1                         */

        /* ---- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ---------- */
        movsd   .Ltwo(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        movsd   .Lb1312(%rip), %xmm5
        mulsd   %xmm6, %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lqtr(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 552(%rsp)        /* b2                         */

        /* ---- b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 --- */
        movsd   .Ltwo(%rip), %xmm5
        mulsd   %xmm3, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        movsd   .Lb1312(%rip), %xmm5
        mulsd   %xmm6, %xmm5
        movsd   .Lthree(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        movsd   .Lfour(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lqtr(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 560(%rsp)        /* b3                         */

        /* ---- tau = |b1 - b3| ----------------------------------- */
        movsd   544(%rsp), %xmm5
        subsd   560(%rsp), %xmm5
        andpd   .Labs(%rip), %xmm5
        movsd   %xmm5, 568(%rsp)        /* tau                        */

        /* ---- ck = 1 + tau/(bk + 1e-36) ------------------------- */
        movsd   544(%rsp), %xmm5
        addsd   .Leps36(%rip), %xmm5
        movsd   568(%rsp), %xmm6
        divsd   %xmm5, %xmm6
        addsd   .Lone(%rip), %xmm6
        movsd   %xmm6, 576(%rsp)        /* c1                         */
        movsd   552(%rsp), %xmm5
        addsd   .Leps36(%rip), %xmm5
        movsd   568(%rsp), %xmm6
        divsd   %xmm5, %xmm6
        addsd   .Lone(%rip), %xmm6
        movsd   %xmm6, 584(%rsp)        /* c2                         */
        movsd   560(%rsp), %xmm5
        addsd   .Leps36(%rip), %xmm5
        movsd   568(%rsp), %xmm6
        divsd   %xmm5, %xmm6
        addsd   .Lone(%rip), %xmm6
        movsd   %xmm6, 592(%rsp)        /* c3                         */

        /* ---- right: d = (0.1, 0.6, 0.3) ------------------------ */
        movsd   .Lc010(%rip), %xmm5
        mulsd   576(%rsp), %xmm5
        movsd   .Lc060(%rip), %xmm6
        mulsd   584(%rsp), %xmm6
        movsd   .Lc030(%rip), %xmm7
        mulsd   592(%rsp), %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        divsd   %xmm8, %xmm5            /* w1                         */
        divsd   %xmm8, %xmm6            /* w2                         */
        divsd   %xmm8, %xmm7            /* w3                         */

        movsd   .Ltwo(%rip), %xmm8
        mulsd   %xmm0, %xmm8
        movsd   .Lseven(%rip), %xmm9
        mulsd   %xmm1, %xmm9
        subsd   %xmm9, %xmm8
        movsd   .Lleven(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8            /* 2*s0-7*s1+11*s2           */
        mulsd   %xmm5, %xmm8
        divsd   .Lsix(%rip), %xmm8

        movsd   .Lfive(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        subsd   %xmm1, %xmm9
        movsd   .Ltwo(%rip), %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm9           /* -s1+5*s2+2*s3             */
        mulsd   %xmm6, %xmm9
        divsd   .Lsix(%rip), %xmm9
        addsd   %xmm9, %xmm8

        movsd   .Ltwo(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        movsd   .Lfive(%rip), %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm4, %xmm9            /* 2*s2+5*s3-s4              */
        mulsd   %xmm7, %xmm9
        divsd   .Lsix(%rip), %xmm9
        addsd   %xmm9, %xmm8            /* r                          */

        /* r = flat*r + (1-flat)*s2 */
        movsd   232(%rsp), %xmm9
        movapd  %xmm8, %xmm10
        mulsd   %xmm9, %xmm10
        movsd   .Lone(%rip), %xmm11
        subsd   %xmm9, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10
        movsd   %xmm10, 600(%rsp)       /* r                          */

        /* ---- left: d = (0.3, 0.6, 0.1) ------------------------- */
        movsd   .Lc030(%rip), %xmm5
        mulsd   576(%rsp), %xmm5
        movsd   .Lc060(%rip), %xmm6
        mulsd   584(%rsp), %xmm6
        movsd   .Lc010(%rip), %xmm7
        mulsd   592(%rsp), %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        divsd   %xmm8, %xmm5            /* w1                         */
        divsd   %xmm8, %xmm6            /* w2                         */
        divsd   %xmm8, %xmm7            /* w3                         */

        movsd   .Lfive(%rip), %xmm8
        mulsd   %xmm1, %xmm8
        subsd   %xmm0, %xmm8
        movsd   .Ltwo(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8            /* -s0+5*s1+2*s2             */
        mulsd   %xmm5, %xmm8
        divsd   .Lsix(%rip), %xmm8

        movsd   .Ltwo(%rip), %xmm9
        mulsd   %xmm1, %xmm9
        movsd   .Lfive(%rip), %xmm10
        mulsd   %xmm2, %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm3, %xmm9            /* 2*s1+5*s2-s3              */
        mulsd   %xmm6, %xmm9
        divsd   .Lsix(%rip), %xmm9
        addsd   %xmm9, %xmm8

        movsd   .Lleven(%rip), %xmm9
        mulsd   %xmm2, %xmm9
        movsd   .Lseven(%rip), %xmm10
        mulsd   %xmm3, %xmm10
        subsd   %xmm10, %xmm9
        movsd   .Ltwo(%rip), %xmm10
        mulsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm9           /* 11*s2-7*s3+2*s4           */
        mulsd   %xmm7, %xmm9
        divsd   .Lsix(%rip), %xmm9
        addsd   %xmm9, %xmm8            /* l                          */

        /* l = flat*l + (1-flat)*s2 */
        movsd   232(%rsp), %xmm9
        movapd  %xmm8, %xmm10
        mulsd   %xmm9, %xmm10
        movsd   .Lone(%rip), %xmm11
        subsd   %xmm9, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10          /* l                          */

        /* ---- monotonicity: (r-s2)*(s2-l) <= 0 -> r=l=s2 -------- */
        movsd   600(%rsp), %xmm0        /* r                          */
        subsd   %xmm2, %xmm0            /* r - s2                     */
        movapd  %xmm2, %xmm1
        subsd   %xmm10, %xmm1           /* s2 - l                     */
        mulsd   %xmm1, %xmm0
        pxor    %xmm1, %xmm1
        ucomisd %xmm1, %xmm0            /* (r-s2)*(s2-l) ? 0          */
        ja      .Lmono_ok
        movapd  %xmm2, %xmm10
        movsd   %xmm2, 600(%rsp)
.Lmono_ok:
        movsd   600(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp,%rdx)    /* right[c][k]                */
        movsd   %xmm10, (%rsp,%rdx)     /* left[c][k]                 */

        addq    $8, %rdx
        cmpq    $48, %rdx
        jle     .Lkloop

        /* ---- density / pressure floors on both face states ----- */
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

/* ==================== 3. Riemann flux at face f = c ============== */
        testq   %r11, %r11
        js      .Ladvance               /* c = -1 : no face yet       */

        /* --- tiny test on rho_L, rho_R, p_L, p_R --- */
        xorl    %esi, %esi
        movsd   192(%rsp), %xmm8        /* tiny                       */

        movsd   128(%rsp), %xmm0        /* rho_L                      */
        ucomisd %xmm8, %xmm0
        jae     1f
        pxor    %xmm9, %xmm9
        ucomisd %xmm0, %xmm9
        jae     1f
        movl    $1, %esi
1:
        movsd   (%rsp), %xmm0           /* rho_R                      */
        ucomisd %xmm8, %xmm0
        jae     1f
        pxor    %xmm9, %xmm9
        ucomisd %xmm0, %xmm9
        jae     1f
        movl    $1, %esi
1:
        movsd   160(%rsp), %xmm0        /* p_L                        */
        ucomisd %xmm8, %xmm0
        jae     1f
        pxor    %xmm9, %xmm9
        ucomisd %xmm0, %xmm9
        jae     1f
        movl    $1, %esi
1:
        movsd   32(%rsp), %xmm0         /* p_R                        */
        ucomisd %xmm8, %xmm0
        jae     1f
        pxor    %xmm9, %xmm9
        ucomisd %xmm0, %xmm9
        jae     1f
        movl    $1, %esi
1:
        testl   %esi, %esi
        jnz     .Lzero_flux

        /* ------------- left state (right[c-1]) ----------------- */
        movsd   128(%rsp), %xmm0        /* rho_L                      */
        movsd   136(%rsp), %xmm1        /* u_L                        */
        movsd   144(%rsp), %xmm2        /* v_L                        */
        movsd   152(%rsp), %xmm3        /* w_L                        */
        movsd   160(%rsp), %xmm4        /* p_L                        */
        movsd   168(%rsp), %xmm5        /* gamma_L                    */
        movsd   176(%rsp), %xmm6        /* re_L                       */
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7
        movsd   %xmm7, 480(%rsp)        /* c_L                        */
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
        addsd   %xmm6, %xmm7            /* E_L                        */
        movsd   %xmm0, 288(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 296(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 304(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 312(%rsp)
        movsd   %xmm7, 320(%rsp)        /* U_L done                   */
        movsd   296(%rsp), %xmm8        /* rho_L*u_L                  */
        movsd   %xmm8, 384(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm4, %xmm9
        movsd   %xmm9, 392(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 400(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 408(%rsp)
        movapd  %xmm7, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 416(%rsp)        /* F_L done                   */

        /* ------------- right state (left[c]) -------------------- */
        movsd   (%rsp), %xmm0           /* rho_R                      */
        movsd   8(%rsp), %xmm1          /* u_R                        */
        movsd   16(%rsp), %xmm2         /* v_R                        */
        movsd   24(%rsp), %xmm3         /* w_R                        */
        movsd   32(%rsp), %xmm4         /* p_R                        */
        movsd   40(%rsp), %xmm5         /* gamma_R                    */
        movsd   48(%rsp), %xmm6         /* re_R                       */
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7
        movsd   %xmm7, 488(%rsp)        /* c_R                        */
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
        addsd   %xmm6, %xmm7            /* E_R                        */
        movsd   %xmm0, 336(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 344(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 352(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 360(%rsp)
        movsd   %xmm7, 368(%rsp)        /* U_R done                   */
        movsd   344(%rsp), %xmm8        /* rho_R*u_R                  */
        movsd   %xmm8, 432(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm4, %xmm9
        movsd   %xmm9, 440(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 448(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 456(%rsp)
        movapd  %xmm7, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 464(%rsp)        /* F_R done                   */

        /* ---------------- SL and SR ---------------------------- */
        movsd   136(%rsp), %xmm0
        subsd   480(%rsp), %xmm0
        movsd   8(%rsp), %xmm1
        subsd   488(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 496(%rsp)        /* SL                         */
        movsd   136(%rsp), %xmm2
        addsd   480(%rsp), %xmm2
        movsd   8(%rsp), %xmm3
        addsd   488(%rsp), %xmm3
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, 504(%rsp)        /* SR                         */

        /* ------------- hybrid / HLLC selection ----------------- */
        testq   %rbx, %rbx
        je      .Lnonhyb
        movq    -8(%r14,%r11,8), %rax   /* shock of cell f-1          */
        orq     (%r14,%r11,8), %rax     /* shock of cell f            */
        je      .Lnonhyb

        pxor    %xmm1, %xmm1
        ucomisd %xmm1, %xmm0            /* SL ? 0                     */
        ja      .Luse_FL                /* SL > 0                     */
        ucomisd %xmm1, %xmm2            /* SR ? 0                     */
        jb      .Luse_FR                /* SR < 0                     */
        jmp     .Lhll

.Lnonhyb:
        pxor    %xmm1, %xmm1
        ucomisd %xmm1, %xmm0            /* SL ? 0                     */
        jae     .Luse_FL                /* SL >= 0                    */

/* --------------------- HLLC flux -------------------------------- */
.Lhllc:
        movsd   496(%rsp), %xmm1
        subsd   136(%rsp), %xmm1        /* SL - u_L                   */
        movsd   504(%rsp), %xmm0
        subsd   8(%rsp), %xmm0          /* SR - u_R                   */

        movsd   (%rsp), %xmm2           /* rho_R                      */
        mulsd   8(%rsp), %xmm2          /* rho_R*u_R                  */
        mulsd   %xmm0, %xmm2
        movsd   128(%rsp), %xmm3        /* rho_L                      */
        mulsd   136(%rsp), %xmm3        /* rho_L*u_L                  */
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        addsd   160(%rsp), %xmm2        /* + p_L                      */
        subsd   32(%rsp), %xmm2         /* - p_R                      */

        movsd   (%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   128(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        subsd   %xmm4, %xmm3            /* denominator                */
        divsd   %xmm3, %xmm2            /* qs                         */
        movsd   %xmm2, 512(%rsp)

        movsd   128(%rsp), %xmm3
        mulsd   %xmm1, %xmm3            /* rho_L*(SL-u_L)             */
        movapd  %xmm2, %xmm4
        subsd   136(%rsp), %xmm4        /* qs - u_L                   */
        mulsd   %xmm4, %xmm3
        addsd   160(%rsp), %xmm3        /* + p_L                      */
        movsd   %xmm3, 520(%rsp)        /* ps                         */

        pxor    %xmm0, %xmm0
        ucomisd %xmm2, %xmm0            /* 0 ? qs                     */
        jbe     .LkL                    /* qs >= 0                    */
        movsd   504(%rsp), %xmm3
        ucomisd %xmm0, %xmm3            /* SR ? 0                     */
        jae     .LkR                    /* SR >= 0                    */
        jmp     .Luse_FR

/* --------- HLLC with K = L ------------------------------------- */
.LkL:
        movsd   496(%rsp), %xmm0
        movsd   %xmm0, 528(%rsp)        /* S = SL                     */
        subsd   512(%rsp), %xmm0
        movsd   %xmm0, 536(%rsp)        /* d = S - qs                 */

        movsd   528(%rsp), %xmm8
        subsd   136(%rsp), %xmm8        /* A = S - u_L                */

        movsd   128(%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   536(%rsp), %xmm0        /* Us0                        */
        movapd  %xmm0, %xmm1
        mulsd   512(%rsp), %xmm1        /* Us1 = Us0*qs               */
        movsd   128(%rsp), %xmm2
        mulsd   144(%rsp), %xmm2
        mulsd   %xmm8, %xmm2
        divsd   536(%rsp), %xmm2        /* Us2                        */
        movsd   128(%rsp), %xmm3
        mulsd   152(%rsp), %xmm3
        mulsd   %xmm8, %xmm3
        divsd   536(%rsp), %xmm3        /* Us3                        */
        movsd   320(%rsp), %xmm4        /* E_L                        */
        mulsd   %xmm8, %xmm4
        divsd   536(%rsp), %xmm4
        movsd   520(%rsp), %xmm5
        mulsd   512(%rsp), %xmm5        /* ps*qs                      */
        movsd   160(%rsp), %xmm6
        mulsd   136(%rsp), %xmm6        /* p_L*u_L                    */
        subsd   %xmm6, %xmm5
        divsd   536(%rsp), %xmm5
        addsd   %xmm5, %xmm4            /* Us4                        */

        movsd   384(%rsp), %xmm5
        subsd   288(%rsp), %xmm0
        mulsd   528(%rsp), %xmm0
        addsd   %xmm0, %xmm5
        movsd   %xmm5, 240(%rsp)
        movsd   392(%rsp), %xmm5
        subsd   296(%rsp), %xmm1
        mulsd   528(%rsp), %xmm1
        addsd   %xmm1, %xmm5
        movsd   %xmm5, 248(%rsp)
        movsd   400(%rsp), %xmm5
        subsd   304(%rsp), %xmm2
        mulsd   528(%rsp), %xmm2
        addsd   %xmm2, %xmm5
        movsd   %xmm5, 256(%rsp)
        movsd   408(%rsp), %xmm5
        subsd   312(%rsp), %xmm3
        mulsd   528(%rsp), %xmm3
        addsd   %xmm3, %xmm5
        movsd   %xmm5, 264(%rsp)
        movsd   416(%rsp), %xmm5
        subsd   320(%rsp), %xmm4
        mulsd   528(%rsp), %xmm4
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 272(%rsp)
        jmp     .Lstore

/* --------- HLLC with K = R ------------------------------------- */
.LkR:
        movsd   504(%rsp), %xmm0
        movsd   %xmm0, 528(%rsp)        /* S = SR                     */
        subsd   512(%rsp), %xmm0
        movsd   %xmm0, 536(%rsp)        /* d = S - qs                 */

        movsd   528(%rsp), %xmm8
        subsd   8(%rsp), %xmm8          /* A = S - u_R                */

        movsd   (%rsp), %xmm0
        mulsd   %xmm8, %xmm0
        divsd   536(%rsp), %xmm0        /* Us0                        */
        movapd  %xmm0, %xmm1
        mulsd   512(%rsp), %xmm1        /* Us1                        */
        movsd   (%rsp), %xmm2
        mulsd   16(%rsp), %xmm2
        mulsd   %xmm8, %xmm2
        divsd   536(%rsp), %xmm2        /* Us2                        */
        movsd   (%rsp), %xmm3
        mulsd   24(%rsp), %xmm3
        mulsd   %xmm8, %xmm3
        divsd   536(%rsp), %xmm3        /* Us3                        */
        movsd   368(%rsp), %xmm4        /* E_R                        */
        mulsd   %xmm8, %xmm4
        divsd   536(%rsp), %xmm4
        movsd   520(%rsp), %xmm5
        mulsd   512(%rsp), %xmm5        /* ps*qs                      */
        movsd   32(%rsp), %xmm6
        mulsd   8(%rsp), %xmm6          /* p_R*u_R                    */
        subsd   %xmm6, %xmm5
        divsd   536(%rsp), %xmm5
        addsd   %xmm5, %xmm4            /* Us4                        */

        movsd   432(%rsp), %xmm5
        subsd   336(%rsp), %xmm0
        mulsd   528(%rsp), %xmm0
        addsd   %xmm0, %xmm5
        movsd   %xmm5, 240(%rsp)
        movsd   440(%rsp), %xmm5
        subsd   344(%rsp), %xmm1
        mulsd   528(%rsp), %xmm1
        addsd   %xmm1, %xmm5
        movsd   %xmm5, 248(%rsp)
        movsd   448(%rsp), %xmm5
        subsd   352(%rsp), %xmm2
        mulsd   528(%rsp), %xmm2
        addsd   %xmm2, %xmm5
        movsd   %xmm5, 256(%rsp)
        movsd   456(%rsp), %xmm5
        subsd   360(%rsp), %xmm3
        mulsd   528(%rsp), %xmm3
        addsd   %xmm3, %xmm5
        movsd   %xmm5, 264(%rsp)
        movsd   464(%rsp), %xmm5
        subsd   368(%rsp), %xmm4
        mulsd   528(%rsp), %xmm4
        addsd   %xmm4, %xmm5
        movsd   %xmm5, 272(%rsp)
        jmp     .Lstore

/* --------------------- HLL flux --------------------------------- */
.Lhll:
        movsd   504(%rsp), %xmm8
        subsd   496(%rsp), %xmm8        /* SR - SL                    */
        movsd   504(%rsp), %xmm9
        mulsd   496(%rsp), %xmm9        /* SR*SL                      */

        /* component 0 */
        movsd   384(%rsp), %xmm0
        mulsd   504(%rsp), %xmm0
        movsd   432(%rsp), %xmm1
        mulsd   496(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   336(%rsp), %xmm1
        subsd   288(%rsp), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm8, %xmm0
        movsd   %xmm0, 240(%rsp)
        /* component 1 */
        movsd   392(%rsp), %xmm0
        mulsd   504(%rsp), %xmm0
        movsd   440(%rsp), %xmm1
        mulsd   496(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   344(%rsp), %xmm1
        subsd   296(%rsp), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm8, %xmm0
        movsd   %xmm0, 248(%rsp)
        /* component 2 */
        movsd   400(%rsp), %xmm0
        mulsd   504(%rsp), %xmm0
        movsd   448(%rsp), %xmm1
        mulsd   496(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   352(%rsp), %xmm1
        subsd   304(%rsp), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm8, %xmm0
        movsd   %xmm0, 256(%rsp)
        /* component 3 */
        movsd   408(%rsp), %xmm0
        mulsd   504(%rsp), %xmm0
        movsd   456(%rsp), %xmm1
        mulsd   496(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   360(%rsp), %xmm1
        subsd   312(%rsp), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm8, %xmm0
        movsd   %xmm0, 264(%rsp)
        /* component 4 */
        movsd   416(%rsp), %xmm0
        mulsd   504(%rsp), %xmm0
        movsd   464(%rsp), %xmm1
        mulsd   496(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   368(%rsp), %xmm1
        subsd   320(%rsp), %xmm1
        mulsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm8, %xmm0
        movsd   %xmm0, 272(%rsp)
        jmp     .Lstore

/* --------------------- flux = F_L -------------------------------- */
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

/* --------------------- flux = F_R -------------------------------- */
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

/* --------------------- flux = 0 --------------------------------- */
.Lzero_flux:
        pxor    %xmm0, %xmm0
        movsd   %xmm0, 240(%rsp)
        movsd   %xmm0, 248(%rsp)
        movsd   %xmm0, 256(%rsp)
        movsd   %xmm0, 264(%rsp)
        movsd   %xmm0, 272(%rsp)

/* =============== 4. artificial viscosity and store =============== */
.Lstore:
        /* nu = cvisc * max(-(u_B-u_A), 0) = cvisc*max(u_A-u_B,0)   */
        movsd   216(%rsp), %xmm0        /* cvisc                      */
        movsd   -48(%r10), %xmm1        /* u_A   (A = cell f-1)       */
        subsd   8(%r10), %xmm1          /* u_A - u_B                  */
        pxor    %xmm2, %xmm2
        maxsd   %xmm2, %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 544(%rsp)        /* nu                         */

        /* 0: rho_A - rho_B */
        movsd   -56(%r10), %xmm0
        subsd   (%r10), %xmm0
        mulsd   544(%rsp), %xmm0
        movsd   %xmm0, 552(%rsp)

        /* 1: rho_A*u_A - rho_B*u_B */
        movsd   -56(%r10), %xmm0
        mulsd   -48(%r10), %xmm0
        movsd   (%r10), %xmm1
        mulsd   8(%r10), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   544(%rsp), %xmm0
        movsd   %xmm0, 560(%rsp)

        /* 2: rho_A*v_A - rho_B*v_B */
        movsd   -56(%r10), %xmm0
        mulsd   -40(%r10), %xmm0
        movsd   (%r10), %xmm1
        mulsd   16(%r10), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   544(%rsp), %xmm0
        movsd   %xmm0, 568(%rsp)

        /* 3: rho_A*w_A - rho_B*w_B */
        movsd   -56(%r10), %xmm0
        mulsd   -32(%r10), %xmm0
        movsd   (%r10), %xmm1
        mulsd   24(%r10), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   544(%rsp), %xmm0
        movsd   %xmm0, 576(%rsp)

        /* 4: rho*0.5*(u^2+v^2+w^2)+re  difference */
        movsd   -48(%r10), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   -40(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   -32(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   -56(%r10), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   -8(%r10), %xmm0
        movsd   8(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%r10), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%r10), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   (%r10), %xmm2
        mulsd   .Lhalf(%rip), %xmm2
        addsd   48(%r10), %xmm2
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

/* ------------- save right[c] for the next face ------------------- */
.Ladvance:
        movsd   64(%rsp), %xmm0
        movsd   %xmm0, 128(%rsp)
        movsd   72(%rsp), %xmm0
        movsd   %xmm0, 136(%rsp)
        movsd   80(%rsp), %xmm0
        movsd   %xmm0, 144(%rsp)
        movsd   88(%rsp), %xmm0
        movsd   %xmm0, 152(%rsp)
        movsd   96(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)
        movsd   104(%rsp), %xmm0
        movsd   %xmm0, 168(%rsp)
        movsd   112(%rsp), %xmm0
        movsd   %xmm0, 176(%rsp)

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

        .section .rodata
        .align 16
.Labs:  .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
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
