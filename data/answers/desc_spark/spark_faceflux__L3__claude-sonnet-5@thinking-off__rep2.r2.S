/* spark_faceflux.S
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * GNU assembler, AT&T syntax, x86-64 SysV ABI.
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* q cell i (i from -4..n+3) at q + (i+4)*56, 56=7*8 bytes per cell.
 * fields: 0 dens,1 u,2 v,3 w,4 pres,5 gamma,6 eint
 *
 * flatN = n+2 cells, representing c = -1..n at index c+1.
 * We allocate flat[flatN], rl[flatN*7], ll[flatN*7] on the heap-like
 * region at the bottom of the stack frame (sized at runtime, but we
 * compute size up front and do one sub of rsp with manual 16-byte align,
 * no re-alignment tricks needed since we don't use aligned loads on it).
 */

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* at this point stack is 16-byte aligned minus 8 (5 pushes + push rbp = 6*8=48, plus return addr 8 = 56, mod 16 = 8) */
    /* we'll just allocate generously and not worry about SSE-aligned loads on the dynamic region since we only use movsd (unaligned-safe) */

    sub     $512, %rsp   /* fixed local slots */

    .set S_N,         -8
    .set S_Q,         -16
    .set S_SHOCK,     -24
    .set S_HYBRID,    -32
    .set S_TINY,      -40
    .set S_SMALLDENS, -48
    .set S_SMALLPRES, -56
    .set S_CVISC,     -64
    .set S_FLUX,      -72
    .set S_FLATN,     -80
    .set S_FLATP,     -88
    .set S_RLP,       -96
    .set S_LLP,       -104
    .set S_SAVEDSP,   -112

    .set S_T0,        -120
    .set S_T1,        -128
    .set S_T2,        -136
    .set S_T3,        -144
    .set S_T4,        -152

    .set S_B1,        -160
    .set S_B2,        -168
    .set S_B3,        -176
    .set S_TAU,       -184
    .set S_C1,        -192
    .set S_C2,        -200
    .set S_C3,        -208
    .set S_RIGHT,     -216
    .set S_LEFT,      -224
    .set S_S2,        -232

    .set S_RHOL,      -240
    .set S_UL,        -248
    .set S_VL,        -256
    .set S_WL,        -264
    .set S_PL,        -272
    .set S_GAML,      -280
    .set S_EINTL,     -288
    .set S_RHOR,      -296
    .set S_UR,        -304
    .set S_VR,        -312
    .set S_WR,        -320
    .set S_PR,        -328
    .set S_GAMR,      -336
    .set S_EINTR,     -344
    .set S_SL,        -352
    .set S_SR,        -360
    .set S_ZEROFLUX,  -368
    .set S_CL,        -376
    .set S_CR,        -384
    .set S_FLX0,      -392
    .set S_FLX1,      -400
    .set S_FLX2,      -408
    .set S_FLX3,      -416
    .set S_FLX4,      -424
    .set S_EL,        -432
    .set S_ER,        -440

    .set S_UCL0,      -448
    .set S_UCL1,      -456
    .set S_UCL2,      -464
    .set S_UCL3,      -472
    .set S_UCL4,      -480
    .set S_UCR0,      -488
    .set S_UCR1,      -496
    .set S_UCR2,      -504
    .set S_UCR3,      -512

    /* need more slots: allocate a second block */
    .set S_UCR4,      -520
    .set S_FFL0,      -528
    .set S_FFL1,      -536
    .set S_FFL2,      -544
    .set S_FFL3,      -552
    .set S_FFL4,      -560
    .set S_FFR0,      -568
    .set S_FFR1,      -576
    .set S_FFR2,      -584
    .set S_FFR3,      -592
    .set S_FFR4,      -600
    .set S_QS,        -608
    .set S_PS,        -616
    .set S_STAR0,     -624
    .set S_STAR1,     -632
    .set S_STAR2,     -640
    .set S_STAR3,     -648
    .set S_STAR4,     -656

    /* increase fixed local area to cover up to -656, round to 16 */
    /* (we already subtracted 512; need more) */
    sub     $256, %rsp   /* total now 512+256=768 bytes local, covers to -768 */

    mov     %rdi, S_N(%rbp)
    mov     %rsi, S_Q(%rbp)
    mov     %rdx, S_SHOCK(%rbp)
    mov     %rcx, S_HYBRID(%rbp)
    movsd   %xmm0, S_TINY(%rbp)
    movsd   %xmm1, S_SMALLDENS(%rbp)
    movsd   %xmm2, S_SMALLPRES(%rbp)
    movsd   %xmm3, S_CVISC(%rbp)
    mov     %r8, S_FLUX(%rbp)

    /* flatN = n+2 */
    mov     %rdi, %rax
    add     $2, %rax
    mov     %rax, S_FLATN(%rbp)

    /* Save rsp before VLA allocation (rsp here is 16-aligned area boundary) */
    mov     %rsp, %r10
    mov     %r10, S_SAVEDSP(%rbp)

    /* bytes needed: flatN*8 + flatN*56 + flatN*56 = flatN*120, plus pad */
    mov     %rax, %rbx          /* rbx = flatN, kept live across step1/2/3 as needed? we'll reload later */
    imul    $120, %rax, %r11
    add     $64, %r11
    and     $-32, %r11          /* round up roughly; extra slack is fine since we add 64 first then mask down could reduce; use safer rounding */
    /* ensure correct round-up: recompute properly */
    mov     %rbx, %rax
    imul    $120, %rax, %rax
    add     $63, %rax
    and     $-32, %rax          /* round up to multiple of 32, with +63 slack ensures >= original */
    mov     %rax, %r11

    sub     %r11, %rsp
    and     $-32, %rsp          /* align base down; we had enough slack from +63 above */

    mov     %rsp, %r14          /* r14 = base for dynamic arrays */
    mov     %r14, S_FLATP(%rbp)

    mov     %rbx, %r12          /* flatN */
    mov     %r12, %rax
    imul    $8, %rax, %rax      /* flat bytes */
    lea     (%r14,%rax), %r15
    mov     %r15, S_RLP(%rbp)

    mov     %r12, %rax
    imul    $56, %rax, %rax     /* rl bytes */
    add     %r15, %rax
    mov     %rax, S_LLP(%rbp)

    /* ===================== STEP 1: flattening ===================== */
    mov     S_N(%rbp), %r12       /* n */
    mov     S_Q(%rbp), %rbx       /* q */
    mov     $-1, %r13             /* c */
.flat_cloop:
    cmp     %r12, %r13
    jg      .flat_cdone

    movsd   .LC_large(%rip), %xmm15   /* running min over j=c-1,c,c+1 */

    mov     $-1, %r8               /* offset in {-1,0,1} */
.flat_jloop:
    mov     %r13, %r9
    add     %r8, %r9               /* j */

    lea     4(%r9), %rax           /* j+4 */

    mov     %rax, %rcx
    sub     $2, %rcx
    imul    $56, %rcx, %rcx
    lea     (%rbx,%rcx), %r10       /* base j-2 */
    movsd   32(%r10), %xmm1         /* p(j-2) */

    mov     %rax, %rcx
    sub     $1, %rcx
    imul    $56, %rcx, %rcx
    lea     (%rbx,%rcx), %r10       /* base j-1 */
    movsd   32(%r10), %xmm2         /* p(j-1) */
    movsd   8(%r10), %xmm10         /* u(j-1) */

    mov     %rax, %rcx
    imul    $56, %rcx, %rcx
    lea     (%rbx,%rcx), %r10       /* base j */
    movsd   32(%r10), %xmm3         /* p(j) */
    movsd   40(%r10), %xmm11        /* gamma(j) */

    mov     %rax, %rcx
    add     $1, %rcx
    imul    $56, %rcx, %rcx
    lea     (%rbx,%rcx), %r10       /* base j+1 */
    movsd   32(%r10), %xmm4         /* p(j+1) */
    movsd   8(%r10), %xmm12         /* u(j+1) */

    mov     %rax, %rcx
    add     $2, %rcx
    imul    $56, %rcx, %rcx
    lea     (%rbx,%rcx), %r10       /* base j+2 */
    movsd   32(%r10), %xmm5         /* p(j+2) */

    /* d = |p(j+1)-p(j-1)| */
    movsd   %xmm4, %xmm6
    subsd   %xmm2, %xmm6
    andpd   .LC_absmask(%rip), %xmm6   /* d */

    /* denom = max(|p(j+2)-p(j-2)|, 1e-99) */
    movsd   %xmm5, %xmm7
    subsd   %xmm1, %xmm7
    andpd   .LC_absmask(%rip), %xmm7
    movsd   .LC_eps99(%rip), %xmm8
    maxsd   %xmm8, %xmm7

    movsd   %xmm6, %xmm9
    divsd   %xmm7, %xmm9               /* beta */

    movsd   %xmm11, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   %xmm6, %xmm14
    divsd   %xmm13, %xmm14             /* z */

    /* val1 = clamp((0.85-beta)/0.1, 0, 1) */
    movsd   .LC_085(%rip), %xmm0
    subsd   %xmm9, %xmm0
    mulsd   .LC_inv010(%rip), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .LC_one(%rip), %xmm1
    minsd   %xmm1, %xmm0

    /* val2 = min(1, (0.75-z)/0.5) */
    movsd   .LC_075(%rip), %xmm2
    subsd   %xmm14, %xmm2
    mulsd   .LC_inv050(%rip), %xmm2
    movsd   .LC_one(%rip), %xmm3
    minsd   %xmm3, %xmm2

    /* candidate = max(val1,val2) */
    maxsd   %xmm2, %xmm0

    /* if u(j+1) < u(j-1): result = candidate; else result = 1 */
    comisd  %xmm10, %xmm12     /* CF=1 if xmm12 < xmm10 i.e. u(j+1) < u(j-1) */
    jb      .flat_use_cand
    movsd   .LC_one(%rip), %xmm0
.flat_use_cand:
    minsd   %xmm0, %xmm15       /* accumulate min */

    cmp     $1, %r8
    je      .flat_jloop_done
    inc     %r8
    jmp     .flat_jloop
.flat_jloop_done:

    /* store flat[c+1] */
    mov     S_FLATP(%rbp), %rax
    mov     %r13, %rdx
    add     $1, %rdx
    movsd   %xmm15, (%rax,%rdx,8)

    inc     %r13
    jmp     .flat_cloop
.flat_cdone:

    /* ===================== STEP 2: reconstruction ===================== */
    mov     S_N(%rbp), %r12
    mov     S_Q(%rbp), %rbx
    mov     $-1, %r13
.recon_cloop:
    cmp     %r12, %r13
    jg      .recon_cdone

    mov     S_FLATP(%rbp), %rax
    mov     %r13, %rdx
    add     $1, %rdx
    movsd   (%rax,%rdx,8), %xmm9        /* coeff for this cell */

    lea     4(%r13), %rax

    mov     %rax, %r8
    sub     $2, %r8
    imul    $56, %r8, %r8
    lea     (%rbx,%r8), %r9             /* base s0 cell */
    mov     %r9, S_T0(%rbp)

    mov     %rax, %r8
    sub     $1, %r8
    imul    $56, %r8, %r8
    lea     (%rbx,%r8), %r9             /* base s1 cell */
    mov     %r9, S_T1(%rbp)

    mov     %rax, %r8
    imul    $56, %r8, %r8
    lea     (%rbx,%r8), %r9             /* base s2 cell */
    mov     %r9, S_T2(%rbp)

    mov     %rax, %r8
    add     $1, %r8
    imul    $56, %r8, %r8
    lea     (%rbx,%r8), %r9             /* base s3 cell */
    mov     %r9, S_T3(%rbp)

    mov     %rax, %r8
    add     $2, %r8
    imul    $56, %r8, %r8
    lea     (%rbx,%r8), %r9             /* base s4 cell */
    mov     %r9, S_T4(%rbp)

    xor     %r9, %r9    /* var index v = 0..6 */
.recon_vloop:
    cmp     $7, %r9
    je      .recon_vdone

    mov     S_T0(%rbp), %rax
    movsd   (%rax,%r9,8), %xmm0     /* s0 */
    mov     S_T1(%rbp), %rax
    movsd   (%rax,%r9,8), %xmm1     /* s1 */
    mov     S_T2(%rbp), %rax
    movsd   (%rax,%r9,8), %xmm2     /* s2 */
    mov     S_T3(%rbp), %rax
    movsd   (%rax,%r9,8), %xmm3     /* s3 */
    mov     S_T4(%rbp), %rax
    movsd   (%rax,%r9,8), %xmm4     /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .LC_two(%rip), %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13o12(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .LC_four(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .LC_three(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC_quarter(%rip), %xmm6
    addsd   %xmm6, %xmm5             /* b1 */
    movsd   %xmm5, S_B1(%rbp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .LC_two(%rip), %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13o12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC_quarter(%rip), %xmm6
    addsd   %xmm6, %xmm5             /* b2 */
    movsd   %xmm5, S_B2(%rbp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   .LC_two(%rip), %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13o12(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .LC_three(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .LC_four(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC_quarter(%rip), %xmm6
    addsd   %xmm6, %xmm5             /* b3 */
    movsd   %xmm5, S_B3(%rbp)

    /* tau = |b1-b3| */
    movsd   S_B1(%rbp), %xmm6
    subsd   %xmm5, %xmm6
    andpd   .LC_absmask(%rip), %xmm6
    movsd   %xmm6, S_TAU(%rbp)

    /* c1 = 1 + tau/(b1+eps) */
    movsd   S_B1(%rbp), %xmm6
    addsd   .LC_eps36(%rip), %xmm6
    movsd   S_TAU(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    addsd   .LC_one(%rip), %xmm7
    movsd   %xmm7, S_C1(%rbp)

    /* c2 = 1 + tau/(b2+eps) */
    movsd   S_B2(%rbp), %xmm6
    addsd   .LC_eps36(%rip), %xmm6
    movsd   S_TAU(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    addsd   .LC_one(%rip), %xmm7
    movsd   %xmm7, S_C2(%rbp)

    /* c3 = 1 + tau/(b3+eps) */
    movsd   S_B3(%rbp), %xmm6
    addsd   .LC_eps36(%rip), %xmm6
    movsd   S_TAU(%rbp), %xmm7
    divsd   %xmm6, %xmm7
    addsd   .LC_one(%rip), %xmm7
    movsd   %xmm7, S_C3(%rbp)

    /* ---- right-face raw value ---- */
    movsd   %xmm0, %xmm5
    mulsd   .LC_two(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .LC_seven(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .LC_eleven(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .LC_sixth(%rip), %xmm5        /* pR1 */

    movsd   %xmm1, %xmm6
    xorpd   .LC_signmask(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .LC_five(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .LC_two(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .LC_sixth(%rip), %xmm6        /* pR2 */

    movsd   %xmm2, %xmm7
    mulsd   .LC_two(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .LC_five(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   .LC_sixth(%rip), %xmm7        /* pR3 */

    movsd   S_C1(%rbp), %xmm8
    mulsd   .LC_p1(%rip), %xmm8           /* w1 */
    movsd   S_C2(%rbp), %xmm10
    mulsd   .LC_p6(%rip), %xmm10          /* w2 */
    movsd   S_C3(%rbp), %xmm11
    mulsd   .LC_p3(%rip), %xmm11          /* w3 */
    movsd   %xmm8, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12                /* sum */
    divsd   %xmm12, %xmm8
    divsd   %xmm12, %xmm10
    divsd   %xmm12, %xmm11

    mulsd   %xmm8, %xmm5                  /* w1*pR1 */
    mulsd   %xmm10, %xmm6                 /* w2*pR2 */
    mulsd   %xmm11, %xmm7                 /* w3*pR3 */
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5                  /* xmm5 = right_raw */
    movsd   %xmm5, S_RIGHT(%rbp)

    /* ---- left-face raw value ---- */
    movsd   %xmm0, %xmm6
    xorpd   .LC_signmask(%rip), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .LC_five(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .LC_two(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .LC_sixth(%rip), %xmm6        /* pL1 */

    movsd   %xmm1, %xmm7
    mulsd   .LC_two(%rip), %xmm7
    movsd   %xmm2, %xmm8
    mulsd   .LC_five(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   .LC_sixth(%rip), %xmm7        /* pL2 */

    movsd   %xmm2, %xmm8
    mulsd   .LC_eleven(%rip), %xmm8
    movsd   %xmm3, %xmm10
    mulsd   .LC_seven(%rip), %xmm10
    subsd   %xmm10, %xmm8
    movsd   %xmm4, %xmm10
    mulsd   .LC_two(%rip), %xmm10
    addsd   %xmm10, %xmm8
    mulsd   .LC_sixth(%rip), %xmm8        /* pL3 */

    movsd   S_C1(%rbp), %xmm10
    mulsd   .LC_p3(%rip), %xmm10
    movsd   S_C2(%rbp), %xmm11
    mulsd   .LC_p6(%rip), %xmm11
    movsd   S_C3(%rbp), %xmm12
    mulsd   .LC_p1(%rip), %xmm12
    movsd   %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13
    divsd   %xmm13, %xmm10
    divsd   %xmm13, %xmm11
    divsd   %xmm13, %xmm12

    mulsd   %xmm10, %xmm6                 /* w1*pL1 */
    mulsd   %xmm11, %xmm7                 /* w2*pL2 */
    mulsd   %xmm12, %xmm8                 /* w3*pL3 */
    addsd   %xmm7, %xmm6
    addsd   %xmm8, %xmm6                  /* xmm6 = left_raw */
    movsd   %xmm6, S_LEFT(%rbp)

    movsd   %xmm2, S_S2(%rbp)             /* stash s2 */

    /* mix: val = coeff*val + (1-coeff)*s2 */
    movsd   .LC_one(%rip), %xmm13
    subsd   %xmm9, %xmm13                 /* 1-coeff */

    movsd   S_RIGHT(%rbp), %xmm5
    mulsd   %xmm9, %xmm5
    movsd   S_S2(%rbp), %xmm7
    movsd   %xmm7, %xmm8
    mulsd   %xmm13, %xmm8
    addsd   %xmm8, %xmm5                  /* right mixed */

    movsd   S_LEFT(%rbp), %xmm6
    mulsd   %xmm9, %xmm6
    movsd   %xmm7, %xmm8
    mulsd   %xmm13, %xmm8
    addsd   %xmm8, %xmm6                  /* left mixed */

    /* if (right-s2)*(s2-left) <= 0, both = s2 */
    movsd   %xmm5, %xmm10
    subsd   %xmm7, %xmm10                 /* right - s2 */
    movsd   %xmm7, %xmm11
    subsd   %xmm6, %xmm11                 /* s2 - left */
    mulsd   %xmm11, %xmm10                 /* product */
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm10                 /* compare product vs 0 */
    ja      .recon_keep                    /* product > 0 -> keep */
    movsd   %xmm7, %xmm5
    movsd   %xmm7, %xmm6
.recon_keep:

    /* clamp density (var 0) to >= smalldens, pressure (var 4) to >= smallpres */
    cmp     $0, %r9
    jne     .recon_notdens
    movsd   S_SMALLDENS(%rbp), %xmm13
    maxsd   %xmm13, %xmm5
    maxsd   %xmm13, %xmm6
    jmp     .recon_clampdone
.recon_notdens:
    cmp     $4, %r9
    jne     .recon_clampdone
    movsd   S_SMALLPRES(%rbp), %xmm13
    maxsd   %xmm13, %xmm5
    maxsd   %xmm13, %xmm6
.recon_clampdone:

    /* store into rl[c+1][var]=right(xmm5), ll[c+1][var]=left(xmm6) */
    mov     S_RLP(%rbp), %rax
    mov     %r13, %rdx
    add     $1, %rdx
    imul    $56, %rdx, %rdx
    lea     (%rax,%rdx), %r10
    movsd   %xmm5, (%r10,%r9,8)

    mov     S_LLP(%rbp), %rax
    lea     (%rax,%rdx), %r10
    movsd   %xmm6, (%r10,%r9,8)

    inc     %r9
    jmp     .recon_vloop
.recon_vdone:

    inc     %r13
    jmp     .recon_cloop
.recon_cdone:

    /* ===================== STEP 3+4: fluxes per face ===================== */
    mov     S_N(%rbp), %r12
    xor     %r13, %r13     /* face f = 0..n */
.face_loop:
    cmp     %r12, %r13
    jg      .face_done

    /* left state = rl[(f-1)+1] = rl[f] ; right state = ll[f+1] */
    mov     S_RLP(%rbp), %rax
    mov     %r13, %rdx
    imul    $56, %rdx, %rdx
    lea     (%rax,%rdx), %rsi      /* left state ptr */

    mov     S_LLP(%rbp), %rax
    mov     %r13, %rdx
    add     $1, %rdx
    imul    $56, %rdx, %rdx
    lea     (%rax,%rdx), %r10      /* right state ptr */

    movsd   0(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    movsd   32(%rsi), %xmm4
    movsd   40(%rsi), %xmm5
    movsd   48(%rsi), %xmm6

    movsd   0(%r10), %xmm7
    movsd   8(%r10), %xmm8
    movsd   16(%r10), %xmm9
    movsd   24(%r10), %xmm10
    movsd   32(%r10), %xmm11
    movsd   40(%r10), %xmm12
    movsd   48(%r10), %xmm13

    movsd   %xmm0, S_RHOL(%rbp)
    movsd   %xmm1, S_UL(%rbp)
    movsd   %xmm2, S_VL(%rbp)
    movsd   %xmm3, S_WL(%rbp)
    movsd   %xmm4, S_PL(%rbp)
    movsd   %xmm5, S_GAML(%rbp)
    movsd   %xmm6, S_EINTL(%rbp)
    movsd   %xmm7, S_RHOR(%rbp)
    movsd   %xmm8, S_UR(%rbp)
    movsd   %xmm9, S_VR(%rbp)
    movsd   %xmm10, S_WR(%rbp)
    movsd   %xmm11, S_PR(%rbp)
    movsd   %xmm12, S_GAMR(%rbp)
    movsd   %xmm13, S_EINTR(%rbp)

    /* check: if any of the two densities or two pressures is >0 but <tiny -> zero flux */
    movsd   S_TINY(%rbp), %xmm14
    xorpd   %xmm15, %xmm15
    mov     $0, %r8d

    movsd   S_RHOL(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jbe     .chk1
    comisd  %xmm0, %xmm14
    jbe     .chk1
    mov     $1, %r8d
.chk1:
    movsd   S_RHOR(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jbe     .chk2
    comisd  %xmm0, %xmm14
    jbe     .chk2
    mov     $1, %r8d
.chk2:
    movsd   S_PL(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jbe     .chk3
    comisd  %xmm0, %xmm14
    jbe     .chk3
    mov     $1, %r8d
.chk3:
    movsd   S_PR(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jbe     .chk4
    comisd  %xmm0, %xmm14
    jbe     .chk4
    mov     $1, %r8d
.chk4:
    mov     %r8d, S_ZEROFLUX(%rbp)

    cmp     $1, %r8d
    je      .face_zero_riemann

    movsd   S_GAML(%rbp), %xmm0
    mulsd   S_PL(%rbp), %xmm0
    divsd   S_RHOL(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, S_CL(%rbp)

    movsd   S_GAMR(%rbp), %xmm0
    mulsd   S_PR(%rbp), %xmm0
    divsd   S_RHOR(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, S_CR(%rbp)

    movsd   S_UL(%rbp), %xmm0
    subsd   S_CL(%rbp), %xmm0
    movsd   S_UR(%rbp), %xmm1
    subsd   S_CR(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, S_SL(%rbp)

    movsd   S_UL(%rbp), %xmm0
    addsd   S_CL(%rbp), %xmm0
    movsd   S_UR(%rbp), %xmm1
    addsd   S_CR(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_SR(%rbp)

    movsd   S_UL(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   S_VL(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   S_WL(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    mulsd   S_RHOL(%rbp), %xmm0
    addsd   S_EINTL(%rbp), %xmm0
    movsd   %xmm0, S_EL(%rbp)

    movsd   S_UR(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   S_VR(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   S_WR(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    mulsd   S_RHOR(%rbp), %xmm0
    addsd   S_EINTR(%rbp), %xmm0
    movsd   %xmm0, S_ER(%rbp)

    movsd   S_RHOL(%rbp), %xmm0
    movsd   %xmm0, S_UCL0(%rbp)
    movsd   S_UL(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UCL1(%rbp)
    movsd   S_VL(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UCL2(%rbp)
    movsd   S_WL(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UCL3(%rbp)
    movsd   S_EL(%rbp), %xmm1
    movsd   %xmm1, S_UCL4(%rbp)

    movsd   S_RHOR(%rbp), %xmm0
    movsd   %xmm0, S_UCR0(%rbp)
    movsd   S_UR(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UCR1(%rbp)
    movsd   S_VR(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UCR2(%rbp)
    movsd   S_WR(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UCR3(%rbp)
    movsd   S_ER(%rbp), %xmm1
    movsd   %xmm1, S_UCR4(%rbp)

    movsd   S_UCL1(%rbp), %xmm0
    movsd   %xmm0, S_FFL0(%rbp)
    movsd   S_UL(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   S_PL(%rbp), %xmm1
    movsd   %xmm1, S_FFL1(%rbp)
    movsd   S_VL(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_FFL2(%rbp)
    movsd   S_WL(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_FFL3(%rbp)
    movsd   S_EL(%rbp), %xmm1
    addsd   S_PL(%rbp), %xmm1
    mulsd   S_UL(%rbp), %xmm1
    movsd   %xmm1, S_FFL4(%rbp)

    movsd   S_UCR1(%rbp), %xmm0
    movsd   %xmm0, S_FFR0(%rbp)
    movsd   S_UR(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   S_PR(%rbp), %xmm1
    movsd   %xmm1, S_FFR1(%rbp)
    movsd   S_VR(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_FFR2(%rbp)
    movsd   S_WR(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_FFR3(%rbp)
    movsd   S_ER(%rbp), %xmm1
    addsd   S_PR(%rbp), %xmm1
    mulsd   S_UR(%rbp), %xmm1
    movsd   %xmm1, S_FFR4(%rbp)

    mov     S_HYBRID(%rbp), %rax
    test    %rax, %rax
    jz      .do_hllc

    mov     S_SHOCK(%rbp), %rcx
    mov     %r13, %rax
    mov     (%rcx,%rax,8), %rdx
    mov     %r13, %rax
    add     $1, %rax
    mov     (%rcx,%rax,8), %rax
    or      %rax, %rdx
    test    %rdx, %rdx
    jz      .do_hllc

    /* HLL branch */
    movsd   S_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .hll_left
    movsd   S_SR(%rbp), %xmm0
    comisd  %xmm0, %xmm1
    ja      .hll_right
    jmp     .hll_mid
.hll_left:
    movsd   S_FFL0(%rbp), %xmm0
    movsd   %xmm0, S_FLX0(%rbp)
    movsd   S_FFL1(%rbp), %xmm0
    movsd   %xmm0, S_FLX1(%rbp)
    movsd   S_FFL2(%rbp), %xmm0
    movsd   %xmm0, S_FLX2(%rbp)
    movsd   S_FFL3(%rbp), %xmm0
    movsd   %xmm0, S_FLX3(%rbp)
    movsd   S_FFL4(%rbp), %xmm0
    movsd   %xmm0, S_FLX4(%rbp)
    jmp     .riemann_done
.hll_right:
    movsd   S_FFR0(%rbp), %xmm0
    movsd   %xmm0, S_FLX0(%rbp)
    movsd   S_FFR1(%rbp), %xmm0
    movsd   %xmm0, S_FLX1(%rbp)
    movsd   S_FFR2(%rbp), %xmm0
    movsd   %xmm0, S_FLX2(%rbp)
    movsd   S_FFR3(%rbp), %xmm0
    movsd   %xmm0, S_FLX3(%rbp)
    movsd   S_FFR4(%rbp), %xmm0
    movsd   %xmm0, S_FLX4(%rbp)
    jmp     .riemann_done
.hll_mid:
    movsd   S_SR(%rbp), %xmm13
    movsd   S_SL(%rbp), %xmm14
    movsd   %xmm13, %xmm15
    subsd   %xmm14, %xmm15          /* SR-SL */
    mov     $0, %r9
.hll_mid_loop:
    cmp     $0, %r9
    jne     .hm1
    movsd   S_FFL0(%rbp), %xmm0
    movsd   S_FFR0(%rbp), %xmm1
    movsd   S_UCL0(%rbp), %xmm2
    movsd   S_UCR0(%rbp), %xmm3
    jmp     .hm_go
.hm1:
    cmp     $1, %r9
    jne     .hm2
    movsd   S_FFL1(%rbp), %xmm0
    movsd   S_FFR1(%rbp), %xmm1
    movsd   S_UCL1(%rbp), %xmm2
    movsd   S_UCR1(%rbp), %xmm3
    jmp     .hm_go
.hm2:
    cmp     $2, %r9
    jne     .hm3
    movsd   S_FFL2(%rbp), %xmm0
    movsd   S_FFR2(%rbp), %xmm1
    movsd   S_UCL2(%rbp), %xmm2
    movsd   S_UCR2(%rbp), %xmm3
    jmp     .hm_go
.hm3:
    cmp     $3, %r9
    jne     .hm4
    movsd   S_FFL3(%rbp), %xmm0
    movsd   S_FFR3(%rbp), %xmm1
    movsd   S_UCL3(%rbp), %xmm2
    movsd   S_UCR3(%rbp), %xmm3
    jmp     .hm_go
.hm4:
    movsd   S_FFL4(%rbp), %xmm0
    movsd   S_FFR4(%rbp), %xmm1
    movsd   S_UCL4(%rbp), %xmm2
    movsd   S_UCR4(%rbp), %xmm3
.hm_go:
    mulsd   %xmm13, %xmm0
    mulsd   %xmm14, %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm3
    mulsd   %xmm13, %xmm3
    mulsd   %xmm14, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm15, %xmm0

    cmp     $0, %r9
    jne     .hs1
    movsd   %xmm0, S_FLX0(%rbp)
    jmp     .hm_next
.hs1:
    cmp     $1, %r9
    jne     .hs2
    movsd   %xmm0, S_FLX1(%rbp)
    jmp     .hm_next
.hs2:
    cmp     $2, %r9
    jne     .hs3
    movsd   %xmm0, S_FLX2(%rbp)
    jmp     .hm_next
.hs3:
    cmp     $3, %r9
    jne     .hs4
    movsd   %xmm0, S_FLX3(%rbp)
    jmp     .hm_next
.hs4:
    movsd   %xmm0, S_FLX4(%rbp)
.hm_next:
    inc     %r9
    cmp     $5, %r9
    jl      .hll_mid_loop
    jmp     .riemann_done

.do_hllc:
    movsd   S_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .hllc_left

    movsd   S_SR(%rbp), %xmm0
    subsd   S_UR(%rbp), %xmm0
    movsd   S_RHOR(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   S_UR(%rbp), %xmm2
    mulsd   %xmm1, %xmm2

    movsd   S_SL(%rbp), %xmm3
    subsd   S_UL(%rbp), %xmm3
    movsd   S_RHOL(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   S_UL(%rbp), %xmm5
    mulsd   %xmm4, %xmm5

    subsd   %xmm5, %xmm2
    addsd   S_PL(%rbp), %xmm2
    subsd   S_PR(%rbp), %xmm2

    movsd   %xmm1, %xmm6
    subsd   %xmm4, %xmm6
    movsd   %xmm2, %xmm7
    divsd   %xmm6, %xmm7
    movsd   %xmm7, S_QS(%rbp)

    movsd   %xmm7, %xmm0
    subsd   S_UL(%rbp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   S_PL(%rbp), %xmm0
    movsd   %xmm0, S_PS(%rbp)

    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm7
    jae     .hllc_use_left_star

    movsd   S_SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .hllc_use_right_star
    movsd   S_FFR0(%rbp), %xmm0
    movsd   %xmm0, S_FLX0(%rbp)
    movsd   S_FFR1(%rbp), %xmm0
    movsd   %xmm0, S_FLX1(%rbp)
    movsd   S_FFR2(%rbp), %xmm0
    movsd   %xmm0, S_FLX2(%rbp)
    movsd   S_FFR3(%rbp), %xmm0
    movsd   %xmm0, S_FLX3(%rbp)
    movsd   S_FFR4(%rbp), %xmm0
    movsd   %xmm0, S_FLX4(%rbp)
    jmp     .riemann_done

.hllc_left:
    movsd   S_FFL0(%rbp), %xmm0
    movsd   %xmm0, S_FLX0(%rbp)
    movsd   S_FFL1(%rbp), %xmm0
    movsd   %xmm0, S_FLX1(%rbp)
    movsd   S_FFL2(%rbp), %xmm0
    movsd   %xmm0, S_FLX2(%rbp)
    movsd   S_FFL3(%rbp), %xmm0
    movsd   %xmm0, S_FLX3(%rbp)
    movsd   S_FFL4(%rbp), %xmm0
    movsd   %xmm0, S_FLX4(%rbp)
    jmp     .riemann_done

.hllc_use_left_star:
    movsd   S_SL(%rbp), %xmm1
    subsd   S_UL(%rbp), %xmm1       /* S-u */
    movsd   S_SL(%rbp), %xmm2
    subsd   S_QS(%rbp), %xmm2       /* S-qs */
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3            /* r */

    movsd   S_RHOL(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, S_STAR0(%rbp)

    movsd   S_QS(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, S_STAR1(%rbp)

    movsd   S_VL(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, S_STAR2(%rbp)

    movsd   S_WL(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, S_STAR3(%rbp)

    movsd   S_EL(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   S_PS(%rbp), %xmm6
    mulsd   S_QS(%rbp), %xmm6
    movsd   S_PL(%rbp), %xmm7
    mulsd   S_UL(%rbp), %xmm7
    subsd   %xmm7, %xmm6
    divsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, S_STAR4(%rbp)

    movsd   S_STAR0(%rbp), %xmm0
    subsd   S_UCL0(%rbp), %xmm0
    mulsd   S_SL(%rbp), %xmm0
    addsd   S_FFL0(%rbp), %xmm0
    movsd   %xmm0, S_FLX0(%rbp)

    movsd   S_STAR1(%rbp), %xmm0
    subsd   S_UCL1(%rbp), %xmm0
    mulsd   S_SL(%rbp), %xmm0
    addsd   S_FFL1(%rbp), %xmm0
    movsd   %xmm0, S_FLX1(%rbp)

    movsd   S_STAR2(%rbp), %xmm0
    subsd   S_UCL2(%rbp), %xmm0
    mulsd   S_SL(%rbp), %xmm0
    addsd   S_FFL2(%rbp), %xmm0
    movsd   %xmm0, S_FLX2(%rbp)

    movsd   S_STAR3(%rbp), %xmm0
    subsd   S_UCL3(%rbp), %xmm0
    mulsd   S_SL(%rbp), %xmm0
    addsd   S_FFL3(%rbp), %xmm0
    movsd   %xmm0, S_FLX3(%rbp)

    movsd   S_STAR4(%rbp), %xmm0
    subsd   S_UCL4(%rbp), %xmm0
    mulsd   S_SL(%rbp), %xmm0
    addsd   S_FFL4(%rbp), %xmm0
    movsd   %xmm0, S_FLX4(%rbp)
    jmp     .riemann_done

.hllc_use_right_star:
    movsd   S_SR(%rbp), %xmm1
    subsd   S_UR(%rbp), %xmm1
    movsd   S_SR(%rbp), %xmm2
    subsd   S_QS(%rbp), %xmm2
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3

    movsd   S_RHOR(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, S_STAR0(%rbp)

    movsd   S_QS(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, S_STAR1(%rbp)

    movsd   S_VR(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, S_STAR2(%rbp)

    movsd   S_WR(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, S_STAR3(%rbp)

    movsd   S_ER(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   S_PS(%rbp), %xmm6
    mulsd   S_QS(%rbp), %xmm6
    movsd   S_PR(%rbp), %xmm7
    mulsd   S_UR(%rbp), %xmm7
    subsd   %xmm7, %xmm6
    divsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, S_STAR4(%rbp)

    movsd   S_STAR0(%rbp), %xmm0
    subsd   S_UCR0(%rbp), %xmm0
    mulsd   S_SR(%rbp), %xmm0
    addsd   S_FFR0(%rbp), %xmm0
    movsd   %xmm0, S_FLX0(%rbp)

    movsd   S_STAR1(%rbp), %xmm0
    subsd   S_UCR1(%rbp), %xmm0
    mulsd   S_SR(%rbp), %xmm0
    addsd   S_FFR1(%rbp), %xmm0
    movsd   %xmm0, S_FLX1(%rbp)

    movsd   S_STAR2(%rbp), %xmm0
    subsd   S_UCR2(%rbp), %xmm0
    mulsd   S_SR(%rbp), %xmm0
    addsd   S_FFR2(%rbp), %xmm0
    movsd   %xmm0, S_FLX2(%rbp)

    movsd   S_STAR3(%rbp), %xmm0
    subsd   S_UCR3(%rbp), %xmm0
    mulsd   S_SR(%rbp), %xmm0
    addsd   S_FFR3(%rbp), %xmm0
    movsd   %xmm0, S_FLX3(%rbp)

    movsd   S_STAR4(%rbp), %xmm0
    subsd   S_UCR4(%rbp), %xmm0
    mulsd   S_SR(%rbp), %xmm0
    addsd   S_FFR4(%rbp), %xmm0
    movsd   %xmm0, S_FLX4(%rbp)
    jmp     .riemann_done

.face_zero_riemann:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, S_FLX0(%rbp)
    movsd   %xmm0, S_FLX1(%rbp)
    movsd   %xmm0, S_FLX2(%rbp)
    movsd   %xmm0, S_FLX3(%rbp)
    movsd   %xmm0, S_FLX4(%rbp)

.riemann_done:
    /* ===================== Step 4: viscosity ===================== */
    mov     S_Q(%rbp), %rbx
    lea     4(%r13), %rax
    sub     $1, %rax
    imul    $56, %rax, %rax
    lea     (%rbx,%rax), %rsi       /* base A */

    lea     4(%r13), %rax
    imul    $56, %rax, %rax
    lea     (%rbx,%rax), %r10       /* base B */

    movsd   0(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    movsd   48(%rsi), %xmm4

    movsd   0(%r10), %xmm5
    movsd   8(%r10), %xmm6
    movsd   16(%r10), %xmm7
    movsd   24(%r10), %xmm8
    movsd   48(%r10), %xmm9

    movsd   %xmm1, %xmm10
    subsd   %xmm6, %xmm10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10
    mulsd   S_CVISC(%rbp), %xmm10    /* nu */

    movsd   %xmm0, %xmm12
    subsd   %xmm5, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   S_FLX0(%rbp), %xmm12
    movsd   %xmm12, S_FLX0(%rbp)

    movsd   %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm5, %xmm13
    mulsd   %xmm6, %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   S_FLX1(%rbp), %xmm12
    movsd   %xmm12, S_FLX1(%rbp)

    movsd   %xmm0, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   %xmm5, %xmm13
    mulsd   %xmm7, %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   S_FLX2(%rbp), %xmm12
    movsd   %xmm12, S_FLX2(%rbp)

    movsd   %xmm0, %xmm12
    mulsd   %xmm3, %xmm12
    movsd   %xmm5, %xmm13
    mulsd   %xmm8, %xmm13
    subsd   %xmm13, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   S_FLX3(%rbp), %xmm12
    movsd   %xmm12, S_FLX3(%rbp)

    movsd   %xmm1, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm3, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   .LC_half(%rip), %xmm12
    mulsd   %xmm0, %xmm12
    addsd   %xmm4, %xmm12

    movsd   %xmm6, %xmm13
    mulsd   %xmm6, %xmm13
    movsd   %xmm7, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .LC_half(%rip), %xmm13
    mulsd   %xmm5, %xmm13
    addsd   %xmm9, %xmm13

    subsd   %xmm13, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   S_FLX4(%rbp), %xmm12
    movsd   %xmm12, S_FLX4(%rbp)

    mov     S_FLUX(%rbp), %rax
    mov     %r13, %rdx
    imul    $40, %rdx, %rdx
    lea     (%rax,%rdx), %r10
    movsd   S_FLX0(%rbp), %xmm0
    movsd   %xmm0, 0(%r10)
    movsd   S_FLX1(%rbp), %xmm0
    movsd   %xmm0, 8(%r10)
    movsd   S_FLX2(%rbp), %xmm0
    movsd   %xmm0, 16(%r10)
    movsd   S_FLX3(%rbp), %xmm0
    movsd   %xmm0, 24(%r10)
    movsd   S_FLX4(%rbp), %xmm0
    movsd   %xmm0, 32(%r10)

    inc     %r13
    jmp     .face_loop
.face_done:

    mov     S_SAVEDSP(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    leave
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.LC_large:      .double 1.0e300
.LC_absmask:    .quad 0x7fffffffffffffff
                .quad 0x7fffffffffffffff
.LC_signmask:   .quad 0x8000000000000000
                .quad 0x8000000000000000
.LC_eps99:      .double 1e-99
.LC_eps36:      .double 1e-36
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_one:        .double 1.0
.LC_two:        .double 2.0
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_five:       .double 5.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_13o12:      .double 1.0833333333333333
.LC_quarter:    .double 0.25
.LC_sixth:      .double 0.16666666666666666
.LC_half:       .double 0.5
.LC_p1:         .double 0.1
.LC_p3:         .double 0.3
.LC_p6:         .double 0.6
.LC_inv010:     .double 10.0
.LC_inv050:     .double 2.0
