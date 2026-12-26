/* ni_faceflux - x86-64 System V, AT&T syntax, SSE2 scalar
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 */

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function

/* ---- frame layout, all relative to %rbp (negative, below saved regs) ----
   Saved regs occupy rbp-8 .. rbp-40 (rbx,r12,r13,r14,r15).
   Scratch starts at rbp-64 to stay clear.                                  */
#define S_N        -64
#define S_Q        -72
#define S_SHOCK    -80
#define S_HYBRID   -88
#define S_FLUX     -96
#define S_TINY    -104
#define S_SMALLD  -112
#define S_SMALLP  -120
#define S_CVISC   -128
#define S_LBUF    -136
#define S_RBUF    -144
#define S_C       -152
#define S_F       -160
#define S_TMP     -168
#define S_TMP2    -176
#define S_COEF    -184
#define S_VR      -192
#define S_VL      -200
#define S_LRHO    -208
#define S_LU      -216
#define S_LV      -224
#define S_LW      -232
#define S_LP      -240
#define S_LG      -248
#define S_LE      -256
#define S_RRHO    -264
#define S_RU      -272
#define S_RV      -280
#define S_RW      -288
#define S_RP      -296
#define S_RG      -304
#define S_RE      -312
#define S_SL      -320
#define S_SR      -328
#define S_QS      -336
#define S_PS      -344
#define S_UL      -400      /* 5 doubles: -400 .. -368 */
#define S_UR      -440
#define S_FL      -480
#define S_FR      -520
#define S_FRAME    576

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                    /* rbp-8  */
    pushq   %r12                    /* rbp-16 */
    pushq   %r13                    /* rbp-24 */
    pushq   %r14                    /* rbp-32 */
    pushq   %r15                    /* rbp-40 */
    subq    $S_FRAME, %rsp          /* rsp = rbp-40-576, below all slots */
    andq    $-32, %rsp

    /* save scalar params */
    movq    %rdi, S_N(%rbp)
    movq    %rsi, S_Q(%rbp)
    movq    %rdx, S_SHOCK(%rbp)
    movq    %rcx, S_HYBRID(%rbp)
    movsd   %xmm0, S_TINY(%rbp)
    movsd   %xmm1, S_SMALLD(%rbp)
    movsd   %xmm2, S_SMALLP(%rbp)
    movsd   %xmm3, S_CVISC(%rbp)
    movq    16(%rbp), %rax          /* 9th arg: flux */
    movq    %rax, S_FLUX(%rbp)

    /* two VLAs of (n+2)*7 doubles for left/right face states of cells -1..n */
    movq    S_N(%rbp), %rax
    addq    $2, %rax
    imulq   $56, %rax, %rbx         /* bytes per buffer */
    leaq    64(%rbx), %rax
    subq    %rax, %rsp
    andq    $-32, %rsp
    movq    %rsp, S_LBUF(%rbp)
    leaq    64(%rbx), %rax
    subq    %rax, %rsp
    andq    $-32, %rsp
    movq    %rsp, S_RBUF(%rbp)

/* ===================== Steps 1 & 2: cells -1 .. n ====================== */
    movq    $-1, S_C(%rbp)
.Lcell_loop:
    movq    S_C(%rbp), %rax
    cmpq    S_N(%rbp), %rax
    jg      .Lcell_done

    /* r12 = &q[7*(c+3)] */
    movq    S_C(%rbp), %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    addq    S_Q(%rbp), %rax
    movq    %rax, %r12

    /* ---------- flattening ---------- */
    movsd   88(%r12), %xmm7         /* p(c+1) = +56+32 */
    subsd   -24(%r12), %xmm7        /* p(c-1) = -56+32 */
    andpd   .Labsmask(%rip), %xmm7  /* d */

    movsd   144(%r12), %xmm1        /* p(c+2) = +112+32 */
    subsd   -80(%r12), %xmm1        /* p(c-2) = -112+32 */
    andpd   .Labsmask(%rip), %xmm1
    maxsd   .Lc1em99(%rip), %xmm1
    movapd  %xmm7, %xmm3
    divsd   %xmm1, %xmm3            /* b */

    movsd   40(%r12), %xmm4         /* gamma(c) */
    mulsd   32(%r12), %xmm4         /* * p(c) */
    movapd  %xmm7, %xmm5
    divsd   %xmm4, %xmm5            /* z */

    movsd   64(%r12), %xmm0         /* u(c+1) = +56+8 */
    comisd  8(%r12), %xmm0          /* u(c+1) vs u(c) */
    jae     .Lflat_one
    jp      .Lflat_one
    movsd   .Lc085(%rip), %xmm0
    subsd   %xmm3, %xmm0
    divsd   .Lc010(%rip), %xmm0
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm0
    movsd   .Lcone(%rip), %xmm6
    minsd   %xmm6, %xmm0            /* t1 in [0,1] */
    movsd   .Lc075(%rip), %xmm1
    subsd   %xmm5, %xmm1
    divsd   .Lc050(%rip), %xmm1
    minsd   %xmm6, %xmm1            /* t2 capped at 1 */
    maxsd   %xmm1, %xmm0
    minsd   %xmm6, %xmm0
    jmp     .Lflat_store
.Lflat_one:
    movsd   .Lcone(%rip), %xmm0
.Lflat_store:
    movsd   %xmm0, S_COEF(%rbp)

    /* destination cell slots */
    movq    S_C(%rbp), %rax
    incq    %rax
    imulq   $56, %rax, %rax
    movq    S_LBUF(%rbp), %r13
    addq    %rax, %r13
    movq    S_RBUF(%rbp), %r14
    addq    %rax, %r14

    xorq    %r15, %r15
.Lvar_loop:
    leaq    (%r12,%r15,8), %rbx
    movsd   -112(%rbx), %xmm8       /* s0 */
    movsd   -56(%rbx),  %xmm9       /* s1 */
    movsd   (%rbx),     %xmm10      /* s2 */
    movsd   56(%rbx),   %xmm11      /* s3 */
    movsd   112(%rbx),  %xmm12      /* s4 */

    /* b1 */
    movapd  %xmm8, %xmm0
    movapd  %xmm9, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm10, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    movapd  %xmm8, %xmm1
    movapd  %xmm9, %xmm2
    mulsd   .Lcfour(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movapd  %xmm10, %xmm2
    mulsd   .Lcthree(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lcquarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm13           /* b1 */

    /* b2 */
    movapd  %xmm9, %xmm0
    movapd  %xmm10, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    movapd  %xmm9, %xmm1
    subsd   %xmm11, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lcquarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm14           /* b2 */

    /* b3 */
    movapd  %xmm10, %xmm0
    movapd  %xmm11, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    movapd  %xmm10, %xmm1
    mulsd   .Lcthree(%rip), %xmm1
    movapd  %xmm11, %xmm2
    mulsd   .Lcfour(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   %xmm12, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lcquarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm15           /* b3 */

    /* tau */
    movapd  %xmm13, %xmm0
    subsd   %xmm15, %xmm0
    andpd   .Labsmask(%rip), %xmm0

    movsd   .Lc1em36(%rip), %xmm3
    movsd   .Lcone(%rip), %xmm4

    movapd  %xmm13, %xmm1
    addsd   %xmm3, %xmm1
    movapd  %xmm0, %xmm5
    divsd   %xmm1, %xmm5
    addsd   %xmm4, %xmm5            /* c1 */

    movapd  %xmm14, %xmm1
    addsd   %xmm3, %xmm1
    movapd  %xmm0, %xmm6
    divsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6            /* c2 */

    movapd  %xmm15, %xmm1
    addsd   %xmm3, %xmm1
    movapd  %xmm0, %xmm7
    divsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7            /* c3 */

    /* ---- right-face value ---- */
    /* pr1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movapd  %xmm8, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   .Lcseven(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm10, %xmm1
    mulsd   .Lceleven(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lcsixth(%rip), %xmm0
    movsd   %xmm0, S_TMP(%rbp)
    /* pr2 = (-s1 + 5 s2 + 2 s3)/6 */
    xorpd   %xmm1, %xmm1
    subsd   %xmm9, %xmm1
    movapd  %xmm10, %xmm2
    mulsd   .Lcfive(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movapd  %xmm11, %xmm2
    addsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .Lcsixth(%rip), %xmm1
    movsd   %xmm1, S_TMP2(%rbp)
    /* pr3 = (2 s2 + 5 s3 - s4)/6 */
    movapd  %xmm10, %xmm2
    addsd   %xmm2, %xmm2
    movapd  %xmm11, %xmm3
    mulsd   .Lcfive(%rip), %xmm3
    addsd   %xmm3, %xmm2
    subsd   %xmm12, %xmm2
    mulsd   .Lcsixth(%rip), %xmm2
    /* weights 0.1c1, 0.6c2, 0.3c3 */
    movapd  %xmm5, %xmm0
    mulsd   .Lcp1(%rip), %xmm0
    movapd  %xmm6, %xmm1
    mulsd   .Lcp6(%rip), %xmm1
    movapd  %xmm7, %xmm3
    mulsd   .Lcp3(%rip), %xmm3
    movapd  %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm3, %xmm4
    mulsd   S_TMP(%rbp), %xmm0
    mulsd   S_TMP2(%rbp), %xmm1
    mulsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, S_VR(%rbp)

    /* ---- left-face value ---- */
    /* pl1 = (-s0 + 5 s1 + 2 s2)/6 */
    xorpd   %xmm0, %xmm0
    subsd   %xmm8, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   .Lcfive(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm10, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lcsixth(%rip), %xmm0
    movsd   %xmm0, S_TMP(%rbp)
    /* pl2 = (2 s1 + 5 s2 - s3)/6 */
    movapd  %xmm9, %xmm1
    addsd   %xmm1, %xmm1
    movapd  %xmm10, %xmm2
    mulsd   .Lcfive(%rip), %xmm2
    addsd   %xmm2, %xmm1
    subsd   %xmm11, %xmm1
    mulsd   .Lcsixth(%rip), %xmm1
    movsd   %xmm1, S_TMP2(%rbp)
    /* pl3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movapd  %xmm10, %xmm2
    mulsd   .Lceleven(%rip), %xmm2
    movapd  %xmm11, %xmm3
    mulsd   .Lcseven(%rip), %xmm3
    subsd   %xmm3, %xmm2
    movapd  %xmm12, %xmm3
    addsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   .Lcsixth(%rip), %xmm2
    /* weights 0.3c1, 0.6c2, 0.1c3 */
    movapd  %xmm5, %xmm0
    mulsd   .Lcp3(%rip), %xmm0
    movapd  %xmm6, %xmm1
    mulsd   .Lcp6(%rip), %xmm1
    movapd  %xmm7, %xmm3
    mulsd   .Lcp1(%rip), %xmm3
    movapd  %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm3, %xmm4
    mulsd   S_TMP(%rbp), %xmm0
    mulsd   S_TMP2(%rbp), %xmm1
    mulsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, S_VL(%rbp)

    /* mix with cell value */
    movsd   S_COEF(%rbp), %xmm3
    movsd   .Lcone(%rip), %xmm4
    subsd   %xmm3, %xmm4
    movapd  %xmm10, %xmm5
    mulsd   %xmm4, %xmm5            /* (1-coef)*s2 */
    movsd   S_VR(%rbp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm5, %xmm0            /* vr */
    movsd   S_VL(%rbp), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1            /* vl */

    /* monotonicity check */
    movapd  %xmm0, %xmm2
    subsd   %xmm10, %xmm2
    movapd  %xmm10, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   %xmm6, %xmm2
    xorpd   %xmm7, %xmm7
    comisd  %xmm7, %xmm2
    ja      .Lmono_ok
    movapd  %xmm10, %xmm0
    movapd  %xmm10, %xmm1
.Lmono_ok:
    movsd   %xmm0, (%r14,%r15,8)    /* right-face value */
    movsd   %xmm1, (%r13,%r15,8)    /* left-face value  */

    incq    %r15
    cmpq    $7, %r15
    jl      .Lvar_loop

    /* floors */
    movsd   S_SMALLD(%rbp), %xmm0
    movsd   (%r13), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13)
    movsd   (%r14), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14)
    movsd   S_SMALLP(%rbp), %xmm0
    movsd   32(%r13), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r13)
    movsd   32(%r14), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r14)

    incq    S_C(%rbp)
    jmp     .Lcell_loop
.Lcell_done:

/* ===================== Steps 3 & 4: faces 0 .. n ======================= */
    movq    $0, S_F(%rbp)
.Lface_loop:
    movq    S_F(%rbp), %rax
    cmpq    S_N(%rbp), %rax
    jg      .Lface_done

    /* left state  = rbuf[index f]   (cell f-1) */
    movq    S_F(%rbp), %rax
    imulq   $56, %rax, %rax
    movq    S_RBUF(%rbp), %r13
    addq    %rax, %r13
    /* right state = lbuf[index f+1] (cell f) */
    movq    S_F(%rbp), %rax
    incq    %rax
    imulq   $56, %rax, %rax
    movq    S_LBUF(%rbp), %r14
    addq    %rax, %r14
    /* flux pointer */
    movq    S_F(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    S_FLUX(%rbp), %rax
    movq    %rax, %r15

    movsd   0(%r13), %xmm0
    movsd   %xmm0, S_LRHO(%rbp)
    movsd   8(%r13), %xmm0
    movsd   %xmm0, S_LU(%rbp)
    movsd   16(%r13), %xmm0
    movsd   %xmm0, S_LV(%rbp)
    movsd   24(%r13), %xmm0
    movsd   %xmm0, S_LW(%rbp)
    movsd   32(%r13), %xmm0
    movsd   %xmm0, S_LP(%rbp)
    movsd   40(%r13), %xmm0
    movsd   %xmm0, S_LG(%rbp)
    movsd   48(%r13), %xmm0
    movsd   %xmm0, S_LE(%rbp)

    movsd   0(%r14), %xmm0
    movsd   %xmm0, S_RRHO(%rbp)
    movsd   8(%r14), %xmm0
    movsd   %xmm0, S_RU(%rbp)
    movsd   16(%r14), %xmm0
    movsd   %xmm0, S_RV(%rbp)
    movsd   24(%r14), %xmm0
    movsd   %xmm0, S_RW(%rbp)
    movsd   32(%r14), %xmm0
    movsd   %xmm0, S_RP(%rbp)
    movsd   40(%r14), %xmm0
    movsd   %xmm0, S_RG(%rbp)
    movsd   48(%r14), %xmm0
    movsd   %xmm0, S_RE(%rbp)

    /* vacuum test */
    movsd   S_LRHO(%rbp), %xmm0
    minsd   S_RRHO(%rbp), %xmm0
    minsd   S_LP(%rbp), %xmm0
    minsd   S_RP(%rbp), %xmm0
    comisd  S_TINY(%rbp), %xmm0
    jb      .Lzero_flux

    /* sound speeds */
    movsd   S_LG(%rbp), %xmm0
    mulsd   S_LP(%rbp), %xmm0
    divsd   S_LRHO(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm13           /* aL */
    movsd   S_RG(%rbp), %xmm1
    mulsd   S_RP(%rbp), %xmm1
    divsd   S_RRHO(%rbp), %xmm1
    sqrtsd  %xmm1, %xmm14           /* aR */

    movsd   S_LU(%rbp), %xmm2
    subsd   %xmm13, %xmm2
    movsd   S_RU(%rbp), %xmm3
    subsd   %xmm14, %xmm3
    minsd   %xmm3, %xmm2
    movsd   %xmm2, S_SL(%rbp)
    movsd   S_LU(%rbp), %xmm2
    addsd   %xmm13, %xmm2
    movsd   S_RU(%rbp), %xmm3
    addsd   %xmm14, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, S_SR(%rbp)

    /* conserved UL */
    movsd   S_LRHO(%rbp), %xmm0
    movsd   %xmm0, S_UL+0(%rbp)
    movsd   S_LU(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UL+8(%rbp)
    movsd   S_LV(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UL+16(%rbp)
    movsd   S_LW(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UL+24(%rbp)
    movsd   S_LU(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   S_LV(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   S_LW(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .Lchalf(%rip), %xmm2
    addsd   S_LE(%rbp), %xmm2
    movsd   %xmm2, S_UL+32(%rbp)

    /* conserved UR */
    movsd   S_RRHO(%rbp), %xmm0
    movsd   %xmm0, S_UR+0(%rbp)
    movsd   S_RU(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UR+8(%rbp)
    movsd   S_RV(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UR+16(%rbp)
    movsd   S_RW(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UR+24(%rbp)
    movsd   S_RU(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   S_RV(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   S_RW(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .Lchalf(%rip), %xmm2
    addsd   S_RE(%rbp), %xmm2
    movsd   %xmm2, S_UR+32(%rbp)

    /* physical flux FL */
    movsd   S_LU(%rbp), %xmm7
    movsd   S_UL+0(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FL+0(%rbp)
    movsd   S_UL+8(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   S_LP(%rbp), %xmm0
    movsd   %xmm0, S_FL+8(%rbp)
    movsd   S_UL+16(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FL+16(%rbp)
    movsd   S_UL+24(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FL+24(%rbp)
    movsd   S_UL+32(%rbp), %xmm0
    addsd   S_LP(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FL+32(%rbp)

    /* physical flux FR */
    movsd   S_RU(%rbp), %xmm7
    movsd   S_UR+0(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FR+0(%rbp)
    movsd   S_UR+8(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   S_RP(%rbp), %xmm0
    movsd   %xmm0, S_FR+8(%rbp)
    movsd   S_UR+16(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FR+16(%rbp)
    movsd   S_UR+24(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FR+24(%rbp)
    movsd   S_UR+32(%rbp), %xmm0
    addsd   S_RP(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FR+32(%rbp)

    /* branch select: HLL if hybrid && (shock[f] | shock[f+1]) */
    cmpq    $0, S_HYBRID(%rbp)
    je      .Lhllc
    movq    S_SHOCK(%rbp), %rax
    movq    S_F(%rbp), %rcx
    movq    (%rax,%rcx,8), %rbx
    orq     8(%rax,%rcx,8), %rbx
    testq   %rbx, %rbx
    jz      .Lhllc

/* ---------------- HLL ---------------- */
    xorpd   %xmm7, %xmm7
    movsd   S_SL(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    ja      .Lcopy_FL
    movsd   S_SR(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jb      .Lcopy_FR
    movsd   S_SR(%rbp), %xmm5
    movsd   S_SL(%rbp), %xmm6
    movapd  %xmm5, %xmm4
    subsd   %xmm6, %xmm4            /* SR-SL */
    movapd  %xmm5, %xmm3
    mulsd   %xmm6, %xmm3            /* SR*SL */
    xorq    %rbx, %rbx
.Lhll_k:
    movsd   S_FL(%rbp,%rbx,8), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   S_FR(%rbp,%rbx,8), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_UR(%rbp,%rbx,8), %xmm2
    subsd   S_UL(%rbp,%rbx,8), %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)
    incq    %rbx
    cmpq    $5, %rbx
    jl      .Lhll_k
    jmp     .Lvisc

/* ---------------- HLLC ---------------- */
.Lhllc:
    xorpd   %xmm7, %xmm7
    movsd   S_SL(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jae     .Lcopy_FL
    movsd   S_SR(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jb      .Lcopy_FR

    movsd   S_SL(%rbp), %xmm0
    subsd   S_LU(%rbp), %xmm0
    mulsd   S_LRHO(%rbp), %xmm0     /* mL */
    movsd   S_SR(%rbp), %xmm1
    subsd   S_RU(%rbp), %xmm1
    mulsd   S_RRHO(%rbp), %xmm1     /* mR */

    movapd  %xmm1, %xmm2
    mulsd   S_RU(%rbp), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   S_LU(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    addsd   S_LP(%rbp), %xmm2
    subsd   S_RP(%rbp), %xmm2
    movapd  %xmm1, %xmm4
    subsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm2            /* qs */
    movsd   %xmm2, S_QS(%rbp)

    movapd  %xmm2, %xmm5
    subsd   S_LU(%rbp), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   S_LP(%rbp), %xmm5       /* ps */
    movsd   %xmm5, S_PS(%rbp)

    xorpd   %xmm7, %xmm7
    movsd   S_QS(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jb      .Lstar_right

    movsd   S_SL(%rbp), %xmm15
    movsd   S_LRHO(%rbp), %xmm8
    movsd   S_LU(%rbp), %xmm9
    movsd   S_LV(%rbp), %xmm10
    movsd   S_LW(%rbp), %xmm11
    movsd   S_LP(%rbp), %xmm12
    movsd   S_UL+32(%rbp), %xmm13
    leaq    S_UL(%rbp), %r12
    leaq    S_FL(%rbp), %rbx
    jmp     .Lstar_common
.Lstar_right:
    movsd   S_SR(%rbp), %xmm15
    movsd   S_RRHO(%rbp), %xmm8
    movsd   S_RU(%rbp), %xmm9
    movsd   S_RV(%rbp), %xmm10
    movsd   S_RW(%rbp), %xmm11
    movsd   S_RP(%rbp), %xmm12
    movsd   S_UR+32(%rbp), %xmm13
    leaq    S_UR(%rbp), %r12
    leaq    S_FR(%rbp), %rbx
.Lstar_common:
    movapd  %xmm15, %xmm0
    subsd   %xmm9, %xmm0            /* k = S-u */
    movapd  %xmm15, %xmm1
    subsd   S_QS(%rbp), %xmm1       /* d = S-qs */
    movapd  %xmm8, %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2            /* rstar */

    movapd  %xmm2, %xmm3
    subsd   0(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   0(%rbx), %xmm3
    movsd   %xmm3, 0(%r15)

    movapd  %xmm2, %xmm3
    mulsd   S_QS(%rbp), %xmm3
    subsd   8(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   8(%rbx), %xmm3
    movsd   %xmm3, 8(%r15)

    movapd  %xmm2, %xmm3
    mulsd   %xmm10, %xmm3
    subsd   16(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   16(%rbx), %xmm3
    movsd   %xmm3, 16(%r15)

    movapd  %xmm2, %xmm3
    mulsd   %xmm11, %xmm3
    subsd   24(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   24(%rbx), %xmm3
    movsd   %xmm3, 24(%r15)

    movapd  %xmm13, %xmm3
    mulsd   %xmm0, %xmm3            /* E*k */
    movsd   S_PS(%rbp), %xmm4
    mulsd   S_QS(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movapd  %xmm12, %xmm4
    mulsd   %xmm9, %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    subsd   32(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   32(%rbx), %xmm3
    movsd   %xmm3, 32(%r15)
    jmp     .Lvisc

.Lcopy_FL:
    movsd   S_FL+0(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   S_FL+8(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   S_FL+16(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   S_FL+24(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   S_FL+32(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lvisc

.Lcopy_FR:
    movsd   S_FR+0(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   S_FR+8(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   S_FR+16(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   S_FR+24(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   S_FR+32(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lvisc

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

/* ---------------- Step 4: viscosity ---------------- */
.Lvisc:
    movsd   S_CVISC(%rbp), %xmm15
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm15
    jp      .Lvisc_do
    je      .Lface_next
.Lvisc_do:
    /* A = cell f-1 -> q + 56*(f+2) ; B = A + 56 */
    movq    S_F(%rbp), %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    addq    S_Q(%rbp), %rax
    movq    %rax, %r12
    leaq    56(%rax), %r13

    movsd   8(%r12), %xmm0
    subsd   8(%r13), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movapd  %xmm0, %xmm14           /* nu */

    movsd   0(%r12), %xmm8          /* rhoA */
    movsd   8(%r12), %xmm1          /* uA */
    movsd   16(%r12), %xmm2         /* vA */
    movsd   24(%r12), %xmm3         /* wA */

    /* mass */
    movapd  %xmm8, %xmm4
    subsd   0(%r13), %xmm4
    mulsd   %xmm14, %xmm4
    addsd   0(%r15), %xmm4
    movsd   %xmm4, 0(%r15)
    /* x-mom */
    movapd  %xmm8, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   0(%r13), %xmm5
    mulsd   8(%r13), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   8(%r15), %xmm4
    movsd   %xmm4, 8(%r15)
    /* y-mom */
    movapd  %xmm8, %xmm4
    mulsd   %xmm2, %xmm4
    movsd   0(%r13), %xmm5
    mulsd   16(%r13), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   16(%r15), %xmm4
    movsd   %xmm4, 16(%r15)
    /* z-mom */
    movapd  %xmm8, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   0(%r13), %xmm5
    mulsd   24(%r13), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   24(%r15), %xmm4
    movsd   %xmm4, 24(%r15)
    /* energy */
    movapd  %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm8, %xmm4
    mulsd   .Lchalf(%rip), %xmm4
    addsd   48(%r12), %xmm4         /* EA */

    movsd   8(%r13), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   16(%r13), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm6
    movsd   24(%r13), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm6
    mulsd   0(%r13), %xmm6
    mulsd   .Lchalf(%rip), %xmm6
    addsd   48(%r13), %xmm6         /* EB */

    subsd   %xmm6, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   32(%r15), %xmm4
    movsd   %xmm4, 32(%r15)

.Lface_next:
    incq    S_F(%rbp)
    jmp     .Lface_loop
.Lface_done:

    /* epilogue: restore callee-saved regs from their fixed rbp slots */
    movq    -40(%rbp), %r15
    movq    -32(%rbp), %r14
    movq    -24(%rbp), %r13
    movq    -16(%rbp), %r12
    movq    -8(%rbp),  %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

/* ------------------------------ constants ------------------------------ */
    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lcone:      .double 1.0
.Lchalf:     .double 0.5
.Lcquarter:  .double 0.25
.Lcthree:    .double 3.0
.Lcfour:     .double 4.0
.Lcfive:     .double 5.0
.Lcseven:    .double 7.0
.Lceleven:   .double 11.0
.Lcsixth:    .double 0.166666666666666666666666666666666
.Lc13_12:    .double 1.083333333333333333333333333333333
.Lc085:      .double 0.85
.Lc075:      .double 0.75
.Lc010:      .double 0.10
.Lc050:      .double 0.50
.Lcp1:       .double 0.1
.Lcp3:       .double 0.3
.Lcp6:       .double 0.6
.Lc1em99:    .double 1e-99
.Lc1em36:    .double 1e-36
    .section .note.GNU-stack,"",@progbits
