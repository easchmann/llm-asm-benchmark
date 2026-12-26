/* spark_faceflux: WENO5 reconstruction + HLL/HLLC flux + artificial viscosity
 * x86-64 System V, GNU as, SSE2 scalar (bit-exact operation ordering).
 * call-id: 057471
 */
        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

/* ---- stack frame layout (offsets from %rsp) ---- */
        .set    PREVP,   0      /* 7 doubles */
        .set    QM,      56     /* 7 doubles */
        .set    QP,      112    /* 7 doubles */
        .set    ULo,     168    /* 5 doubles */
        .set    URo,     208
        .set    FLo,     248
        .set    FRo,     288
        .set    USo,     328
        .set    S_TINY,  368
        .set    S_SDENS, 376
        .set    S_SPRES, 384
        .set    S_CVISC, 392
        .set    S_N,     400
        .set    S_Q,     408
        .set    S_SHOCK, 416
        .set    S_HYB,   424
        .set    S_FLUX,  432
        .set    S_F,     440
        .set    S_SL,    448
        .set    S_SR,    456
        .set    S_QS,    464
        .set    S_PS,    472
        .set    S_NL,    480
        .set    S_DL,    488
        .set    S_NR,    496
        .set    S_DR,    504
        .set    FRAME,   520

spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp

        movq    %rdi, S_N(%rsp)
        movq    %rsi, S_Q(%rsp)
        movq    %rdx, S_SHOCK(%rsp)
        movq    %rcx, S_HYB(%rsp)
        movq    %r8,  S_FLUX(%rsp)
        movsd   %xmm0, S_TINY(%rsp)
        movsd   %xmm1, S_SDENS(%rsp)
        movsd   %xmm2, S_SPRES(%rsp)
        movsd   %xmm3, S_CVISC(%rsp)

        movq    %rdi, %r14              /* n */
        movq    $-1, %r13               /* c */
        leaq    168(%rsi), %r12         /* &Q(c,0) for c = -1 */

/* =================== main loop over cells c = -1 .. n =================== */
.Lcell:

/* ------------------------- flattening(q, c) ------------------------- */
        movsd   .Lone(%rip), %xmm15             /* m = 1.0 */
        leaq    -56(%r12), %rbx                 /* &Q(ii,0), ii = c-1 */
        movl    $3, %r15d
.Lflat:
        movsd   88(%rbx), %xmm0                 /* Q(ii+1,PRES) */
        subsd   -24(%rbx), %xmm0                /* - Q(ii-1,PRES) = dp */
        andpd   .Labs(%rip), %xmm0              /* ad */
        movsd   144(%rbx), %xmm1                /* Q(ii+2,PRES) */
        subsd   -80(%rbx), %xmm1                /* - Q(ii-2,PRES) = dp2 */
        andpd   .Labs(%rip), %xmm1              /* ad2 */
        maxsd   .Le99(%rip), %xmm1              /* ad2 > 1e-99 ? ad2 : 1e-99 */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    /* beta */
        movsd   40(%rbx), %xmm3                 /* GAMC */
        mulsd   32(%rbx), %xmm3                 /* * PRES */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                    /* z */
        movsd   .Lc085(%rip), %xmm5
        subsd   %xmm2, %xmm5                    /* 0.85 - beta */
        divsd   .Lc01s(%rip), %xmm5             /* / (0.85-0.75) */
        minsd   .Lone(%rip), %xmm5
        maxsd   .Lzero(%rip), %xmm5             /* f */
        movsd   64(%rbx), %xmm6                 /* Q(ii+1,VELX) */
        movsd   -48(%rbx), %xmm7                /* Q(ii-1,VELX) */
        comisd  %xmm7, %xmm6
        jb      .Lflat_lt
        movsd   .Lone(%rip), %xmm5              /* f = 1.0 */
        jmp     .Lflat_end
.Lflat_lt:
        movsd   .Lc075(%rip), %xmm8
        subsd   %xmm4, %xmm8                    /* 0.75 - z */
        divsd   .Lhalf(%rip), %xmm8             /* / (0.75-0.25) */
        minsd   .Lone(%rip), %xmm8              /* fz */
        maxsd   %xmm8, %xmm5                    /* f = f>fz ? f : fz */
.Lflat_end:
        minsd   %xmm5, %xmm15                   /* m = m<f ? m : f */
        addq    $56, %rbx
        decl    %r15d
        jnz     .Lflat
        movsd   %xmm15, S_F(%rsp)

/* --------------------------- reconstruct ---------------------------- */
        movsd   S_F(%rsp), %xmm14               /* f */
        movsd   .Lone(%rip), %xmm13
        subsd   %xmm14, %xmm13                  /* 1 - f */
        xorl    %ebx, %ebx                      /* v*8 */
.Lrecv:
        leaq    (%r12,%rbx), %rax
        movsd   -112(%rax), %xmm0               /* s0 */
        movsd   -56(%rax), %xmm1                /* s1 */
        movsd   (%rax), %xmm2                   /* s2 */
        movsd   56(%rax), %xmm3                 /* s3 */
        movsd   112(%rax), %xmm4                /* s4 */

        /* b1 */
        movapd  %xmm1, %xmm8
        mulsd   .Ltwo(%rip), %xmm8
        movapd  %xmm0, %xmm9
        subsd   %xmm8, %xmm9
        addsd   %xmm2, %xmm9                    /* t */
        mulsd   %xmm9, %xmm9
        mulsd   .Lc1312(%rip), %xmm9
        movapd  %xmm1, %xmm10
        mulsd   .Lfour(%rip), %xmm10
        movapd  %xmm0, %xmm11
        subsd   %xmm10, %xmm11
        movapd  %xmm2, %xmm12
        mulsd   .Lthree(%rip), %xmm12
        addsd   %xmm12, %xmm11                  /* u */
        mulsd   %xmm11, %xmm11
        mulsd   .Lquarter(%rip), %xmm11
        addsd   %xmm11, %xmm9
        movapd  %xmm9, %xmm5                    /* b1 */
        /* b2 */
        movapd  %xmm2, %xmm8
        mulsd   .Ltwo(%rip), %xmm8
        movapd  %xmm1, %xmm9
        subsd   %xmm8, %xmm9
        addsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .Lc1312(%rip), %xmm9
        movapd  %xmm1, %xmm11
        subsd   %xmm3, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   .Lquarter(%rip), %xmm11
        addsd   %xmm11, %xmm9
        movapd  %xmm9, %xmm6                    /* b2 */
        /* b3 */
        movapd  %xmm3, %xmm8
        mulsd   .Ltwo(%rip), %xmm8
        movapd  %xmm2, %xmm9
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .Lc1312(%rip), %xmm9
        movapd  %xmm2, %xmm11
        mulsd   .Lthree(%rip), %xmm11
        movapd  %xmm3, %xmm12
        mulsd   .Lfour(%rip), %xmm12
        subsd   %xmm12, %xmm11
        addsd   %xmm4, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   .Lquarter(%rip), %xmm11
        addsd   %xmm11, %xmm9
        movapd  %xmm9, %xmm7                    /* b3 */

        /* tau = |b1-b3|;  bk = 1 + tau/(bk+1e-36) */
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .Labs(%rip), %xmm8              /* tau */
        addsd   .Le36(%rip), %xmm5
        addsd   .Le36(%rip), %xmm6
        addsd   .Le36(%rip), %xmm7
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        addsd   .Lone(%rip), %xmm9
        movapd  %xmm9, %xmm5
        movapd  %xmm8, %xmm9
        divsd   %xmm6, %xmm9
        addsd   .Lone(%rip), %xmm9
        movapd  %xmm9, %xmm6
        divsd   %xmm7, %xmm8
        addsd   .Lone(%rip), %xmm8
        movapd  %xmm8, %xmm7

        /* ---- up ---- */
        movapd  %xmm5, %xmm8
        mulsd   .Lc01(%rip), %xmm8              /* a1 = 0.1*b1 */
        movapd  %xmm6, %xmm9
        mulsd   .Lc06(%rip), %xmm9              /* a2 = 0.6*b2 */
        movapd  %xmm7, %xmm10
        mulsd   .Lc03(%rip), %xmm10             /* a3 = 0.3*b3 */
        movapd  %xmm8, %xmm15
        addsd   %xmm9, %xmm15
        addsd   %xmm10, %xmm15
        movsd   .Lone(%rip), %xmm12
        divsd   %xmm15, %xmm12                  /* inv */
        mulsd   %xmm12, %xmm8
        mulsd   %xmm12, %xmm9
        mulsd   %xmm12, %xmm10
        /* P1 */
        movapd  %xmm0, %xmm11
        mulsd   .Lf13(%rip), %xmm11
        movapd  %xmm1, %xmm15
        mulsd   .Lfm76(%rip), %xmm15
        addsd   %xmm15, %xmm11
        movapd  %xmm2, %xmm15
        mulsd   .Lf116(%rip), %xmm15
        addsd   %xmm15, %xmm11
        mulsd   %xmm11, %xmm8
        /* P2 */
        movapd  %xmm1, %xmm11
        mulsd   .Lfm16(%rip), %xmm11
        movapd  %xmm2, %xmm15
        mulsd   .Lf56(%rip), %xmm15
        addsd   %xmm15, %xmm11
        movapd  %xmm3, %xmm15
        mulsd   .Lf13(%rip), %xmm15
        addsd   %xmm15, %xmm11
        mulsd   %xmm11, %xmm9
        /* P3 */
        movapd  %xmm2, %xmm11
        mulsd   .Lf13(%rip), %xmm11
        movapd  %xmm3, %xmm15
        mulsd   .Lf56(%rip), %xmm15
        addsd   %xmm15, %xmm11
        movapd  %xmm4, %xmm15
        mulsd   .Lfm16(%rip), %xmm15
        addsd   %xmm15, %xmm11
        mulsd   %xmm11, %xmm10
        addsd   %xmm9, %xmm8
        addsd   %xmm10, %xmm8                   /* up */
        mulsd   %xmm14, %xmm8
        movapd  %xmm2, %xmm11
        mulsd   %xmm13, %xmm11
        addsd   %xmm11, %xmm8                   /* up = f*up + (1-f)*s2 */

        /* ---- um ---- */
        movapd  %xmm5, %xmm9
        mulsd   .Lc03(%rip), %xmm9              /* a1 = 0.3*b1 */
        movapd  %xmm6, %xmm10
        mulsd   .Lc06(%rip), %xmm10             /* a2 = 0.6*b2 */
        movapd  %xmm7, %xmm11
        mulsd   .Lc01(%rip), %xmm11             /* a3 = 0.1*b3 */
        movapd  %xmm9, %xmm15
        addsd   %xmm10, %xmm15
        addsd   %xmm11, %xmm15
        movsd   .Lone(%rip), %xmm12
        divsd   %xmm15, %xmm12                  /* inv */
        mulsd   %xmm12, %xmm9
        mulsd   %xmm12, %xmm10
        mulsd   %xmm12, %xmm11
        /* M1 */
        movapd  %xmm0, %xmm12
        mulsd   .Lfm16(%rip), %xmm12
        movapd  %xmm1, %xmm15
        mulsd   .Lf56(%rip), %xmm15
        addsd   %xmm15, %xmm12
        movapd  %xmm2, %xmm15
        mulsd   .Lf13(%rip), %xmm15
        addsd   %xmm15, %xmm12
        mulsd   %xmm12, %xmm9
        /* M2 */
        movapd  %xmm1, %xmm12
        mulsd   .Lf13(%rip), %xmm12
        movapd  %xmm2, %xmm15
        mulsd   .Lf56(%rip), %xmm15
        addsd   %xmm15, %xmm12
        movapd  %xmm3, %xmm15
        mulsd   .Lfm16(%rip), %xmm15
        addsd   %xmm15, %xmm12
        mulsd   %xmm12, %xmm10
        /* M3 */
        movapd  %xmm2, %xmm12
        mulsd   .Lf116(%rip), %xmm12
        movapd  %xmm3, %xmm15
        mulsd   .Lfm76(%rip), %xmm15
        addsd   %xmm15, %xmm12
        movapd  %xmm4, %xmm15
        mulsd   .Lf13(%rip), %xmm15
        addsd   %xmm15, %xmm12
        mulsd   %xmm12, %xmm11
        addsd   %xmm10, %xmm9
        addsd   %xmm11, %xmm9                   /* um */
        mulsd   %xmm14, %xmm9
        movapd  %xmm2, %xmm11
        mulsd   %xmm13, %xmm11
        addsd   %xmm11, %xmm9                   /* um = f*um + (1-f)*s2 */

        /* monotonicity check */
        movapd  %xmm8, %xmm5
        subsd   %xmm2, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm9, %xmm6
        mulsd   %xmm6, %xmm5
        xorpd   %xmm7, %xmm7
        comisd  %xmm7, %xmm5
        ja      .Lrecst
        movapd  %xmm2, %xmm8
        movapd  %xmm2, %xmm9
.Lrecst:
        movsd   %xmm8, QP(%rsp,%rbx)
        movsd   %xmm9, QM(%rsp,%rbx)
        addq    $8, %rbx
        cmpq    $56, %rbx
        jne     .Lrecv

        /* floors */
        movsd   QP+0(%rsp), %xmm0
        maxsd   S_SDENS(%rsp), %xmm0
        movsd   %xmm0, QP+0(%rsp)
        movsd   QP+32(%rsp), %xmm0
        maxsd   S_SPRES(%rsp), %xmm0
        movsd   %xmm0, QP+32(%rsp)
        movsd   QM+0(%rsp), %xmm0
        maxsd   S_SDENS(%rsp), %xmm0
        movsd   %xmm0, QM+0(%rsp)
        movsd   QM+32(%rsp), %xmm0
        maxsd   S_SPRES(%rsp), %xmm0
        movsd   %xmm0, QM+32(%rsp)

/* --------------------------- face c (if c>=0) ------------------------ */
        testq   %r13, %r13
        js      .Lnoflux

        movq    S_FLUX(%rsp), %r15
        movq    %r13, %rax
        imulq   $40, %rax, %rax
        addq    %rax, %r15                      /* F = flux + 5*c */

        xorl    %ebx, %ebx                      /* hll flag */
        cmpq    $0, S_HYB(%rsp)
        je      .Lhllset
        movq    S_SHOCK(%rsp), %rcx
        movq    (%rcx,%r13,8), %rax
        orq     8(%rcx,%r13,8), %rax
        jz      .Lhllset
        movl    $1, %ebx
.Lhllset:
        /* tiny checks */
        movsd   S_TINY(%rsp), %xmm15
        xorpd   %xmm14, %xmm14
        movsd   PREVP+0(%rsp), %xmm0
        comisd  %xmm15, %xmm0
        jae     .Lchk2
        comisd  %xmm14, %xmm0
        ja      .Lzeroflux
.Lchk2:
        movsd   QM+0(%rsp), %xmm0
        comisd  %xmm15, %xmm0
        jae     .Lchk3
        comisd  %xmm14, %xmm0
        ja      .Lzeroflux
.Lchk3:
        movsd   PREVP+32(%rsp), %xmm0
        comisd  %xmm15, %xmm0
        jae     .Lchk4
        comisd  %xmm14, %xmm0
        ja      .Lzeroflux
.Lchk4:
        movsd   QM+32(%rsp), %xmm0
        comisd  %xmm15, %xmm0
        jae     .Lchk5
        comisd  %xmm14, %xmm0
        ja      .Lzeroflux
.Lchk5:
        /* sound speeds, SL, SR */
        movsd   PREVP+40(%rsp), %xmm0
        mulsd   PREVP+32(%rsp), %xmm0
        divsd   PREVP+0(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0                    /* cL */
        movsd   QM+40(%rsp), %xmm1
        mulsd   QM+32(%rsp), %xmm1
        divsd   QM+0(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1                    /* cR */
        movsd   PREVP+8(%rsp), %xmm2            /* uL */
        movsd   QM+8(%rsp), %xmm3               /* uR */
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        minsd   %xmm5, %xmm4
        movsd   %xmm4, S_SL(%rsp)
        movapd  %xmm2, %xmm6
        addsd   %xmm0, %xmm6
        movapd  %xmm3, %xmm7
        addsd   %xmm1, %xmm7
        maxsd   %xmm7, %xmm6
        movsd   %xmm6, S_SR(%rsp)

        /* ---- left conserved state / flux ---- */
        movsd   PREVP+0(%rsp), %xmm8
        movsd   PREVP+8(%rsp), %xmm9
        movsd   PREVP+16(%rsp), %xmm10
        movsd   PREVP+24(%rsp), %xmm11
        movapd  %xmm9, %xmm12
        mulsd   %xmm9, %xmm12
        movapd  %xmm10, %xmm13
        mulsd   %xmm10, %xmm13
        addsd   %xmm13, %xmm12
        movapd  %xmm11, %xmm13
        mulsd   %xmm11, %xmm13
        addsd   %xmm13, %xmm12                  /* u2L */
        movsd   %xmm8, ULo+0(%rsp)
        movapd  %xmm8, %xmm13
        mulsd   %xmm9, %xmm13
        movsd   %xmm13, ULo+8(%rsp)
        movapd  %xmm8, %xmm13
        mulsd   %xmm10, %xmm13
        movsd   %xmm13, ULo+16(%rsp)
        movapd  %xmm8, %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, ULo+24(%rsp)
        movsd   .Lhalf(%rip), %xmm13
        mulsd   %xmm8, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   PREVP+48(%rsp), %xmm13          /* UL[4] */
        movsd   %xmm13, ULo+32(%rsp)
        movapd  %xmm8, %xmm14
        mulsd   %xmm9, %xmm14                   /* FL[0] */
        movsd   %xmm14, FLo+0(%rsp)
        movapd  %xmm14, %xmm15
        mulsd   %xmm9, %xmm15
        addsd   PREVP+32(%rsp), %xmm15
        movsd   %xmm15, FLo+8(%rsp)
        movapd  %xmm14, %xmm15
        mulsd   %xmm10, %xmm15
        movsd   %xmm15, FLo+16(%rsp)
        movapd  %xmm14, %xmm15
        mulsd   %xmm11, %xmm15
        movsd   %xmm15, FLo+24(%rsp)
        movapd  %xmm13, %xmm15
        addsd   PREVP+32(%rsp), %xmm15
        mulsd   %xmm9, %xmm15
        movsd   %xmm15, FLo+32(%rsp)

        /* ---- right conserved state / flux ---- */
        movsd   QM+0(%rsp), %xmm8
        movsd   QM+8(%rsp), %xmm9
        movsd   QM+16(%rsp), %xmm10
        movsd   QM+24(%rsp), %xmm11
        movapd  %xmm9, %xmm12
        mulsd   %xmm9, %xmm12
        movapd  %xmm10, %xmm13
        mulsd   %xmm10, %xmm13
        addsd   %xmm13, %xmm12
        movapd  %xmm11, %xmm13
        mulsd   %xmm11, %xmm13
        addsd   %xmm13, %xmm12                  /* u2R */
        movsd   %xmm8, URo+0(%rsp)
        movapd  %xmm8, %xmm13
        mulsd   %xmm9, %xmm13
        movsd   %xmm13, URo+8(%rsp)
        movapd  %xmm8, %xmm13
        mulsd   %xmm10, %xmm13
        movsd   %xmm13, URo+16(%rsp)
        movapd  %xmm8, %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, URo+24(%rsp)
        movsd   .Lhalf(%rip), %xmm13
        mulsd   %xmm8, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   QM+48(%rsp), %xmm13             /* UR[4] */
        movsd   %xmm13, URo+32(%rsp)
        movapd  %xmm8, %xmm14
        mulsd   %xmm9, %xmm14                   /* FR[0] */
        movsd   %xmm14, FRo+0(%rsp)
        movapd  %xmm14, %xmm15
        mulsd   %xmm9, %xmm15
        addsd   QM+32(%rsp), %xmm15
        movsd   %xmm15, FRo+8(%rsp)
        movapd  %xmm14, %xmm15
        mulsd   %xmm10, %xmm15
        movsd   %xmm15, FRo+16(%rsp)
        movapd  %xmm14, %xmm15
        mulsd   %xmm11, %xmm15
        movsd   %xmm15, FRo+24(%rsp)
        movapd  %xmm13, %xmm15
        addsd   QM+32(%rsp), %xmm15
        mulsd   %xmm9, %xmm15
        movsd   %xmm15, FRo+32(%rsp)

        testl   %ebx, %ebx
        jz      .Lhllc

/* ------------------------------- HLL -------------------------------- */
        movsd   S_SL(%rsp), %xmm0
        movsd   S_SR(%rsp), %xmm1
        xorpd   %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        ja      .Lcopy_FL
        comisd  %xmm2, %xmm1
        jb      .Lcopy_FR
        movapd  %xmm1, %xmm3
        subsd   %xmm0, %xmm3                    /* SR-SL */
        xorl    %eax, %eax
.Lhll_l:
        movsd   FLo(%rsp,%rax), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   FRo(%rsp,%rax), %xmm5
        mulsd   %xmm0, %xmm5
        subsd   %xmm5, %xmm4
        movsd   URo(%rsp,%rax), %xmm6
        subsd   ULo(%rsp,%rax), %xmm6
        movapd  %xmm1, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, (%r15,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhll_l
        jmp     .Lvisc

/* ------------------------------ HLLC -------------------------------- */
.Lhllc:
        movsd   S_SL(%rsp), %xmm0
        movsd   S_SR(%rsp), %xmm1
        xorpd   %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        jae     .Lcopy_FL                       /* SL >= 0 */
        movsd   PREVP+0(%rsp), %xmm8            /* rL */
        movsd   PREVP+8(%rsp), %xmm9            /* uL */
        movsd   QM+0(%rsp), %xmm10              /* rR */
        movsd   QM+8(%rsp), %xmm11              /* uR */
        movapd  %xmm1, %xmm12
        subsd   %xmm11, %xmm12                  /* nR = SR-uR */
        movapd  %xmm0, %xmm13
        subsd   %xmm9, %xmm13                   /* nL = SL-uL */
        movapd  %xmm10, %xmm4
        mulsd   %xmm11, %xmm4
        mulsd   %xmm12, %xmm4
        movapd  %xmm8, %xmm5
        mulsd   %xmm9, %xmm5
        mulsd   %xmm13, %xmm5
        subsd   %xmm5, %xmm4
        addsd   PREVP+32(%rsp), %xmm4
        subsd   QM+32(%rsp), %xmm4
        movapd  %xmm10, %xmm6
        mulsd   %xmm12, %xmm6
        movapd  %xmm8, %xmm7
        mulsd   %xmm13, %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm6, %xmm4                    /* qs */
        movsd   %xmm4, S_QS(%rsp)
        movsd   %xmm13, S_NL(%rsp)
        movsd   %xmm12, S_NR(%rsp)
        movapd  %xmm0, %xmm5
        subsd   %xmm4, %xmm5
        movsd   %xmm5, S_DL(%rsp)
        movapd  %xmm1, %xmm6
        subsd   %xmm4, %xmm6
        movsd   %xmm6, S_DR(%rsp)
        movapd  %xmm8, %xmm7
        mulsd   %xmm13, %xmm7
        movapd  %xmm4, %xmm14
        subsd   %xmm9, %xmm14
        mulsd   %xmm14, %xmm7
        addsd   PREVP+32(%rsp), %xmm7           /* ps */
        movsd   %xmm7, S_PS(%rsp)
        comisd  %xmm2, %xmm4
        jae     .Lqsge
        comisd  %xmm2, %xmm1
        jae     .Lsrge
        jmp     .Lcopy_FR
.Lqsge:
        movsd   S_NL(%rsp), %xmm3
        movsd   S_DL(%rsp), %xmm5
        movsd   ULo+0(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        divsd   %xmm5, %xmm6
        movsd   %xmm6, USo+0(%rsp)
        mulsd   S_QS(%rsp), %xmm6
        movsd   %xmm6, USo+8(%rsp)
        movsd   ULo+16(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        divsd   %xmm5, %xmm6
        movsd   %xmm6, USo+16(%rsp)
        movsd   ULo+24(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        divsd   %xmm5, %xmm6
        movsd   %xmm6, USo+24(%rsp)
        movsd   ULo+32(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        divsd   %xmm5, %xmm6
        movsd   S_PS(%rsp), %xmm7
        mulsd   S_QS(%rsp), %xmm7
        movsd   PREVP+32(%rsp), %xmm8
        mulsd   PREVP+8(%rsp), %xmm8
        subsd   %xmm8, %xmm7
        divsd   %xmm5, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, USo+32(%rsp)
        movsd   S_SL(%rsp), %xmm0
        leaq    FLo(%rsp), %rcx
        leaq    ULo(%rsp), %rdx
        jmp     .Lfinal
.Lsrge:
        movsd   S_NR(%rsp), %xmm3
        movsd   S_DR(%rsp), %xmm5
        movsd   URo+0(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        divsd   %xmm5, %xmm6
        movsd   %xmm6, USo+0(%rsp)
        mulsd   S_QS(%rsp), %xmm6
        movsd   %xmm6, USo+8(%rsp)
        movsd   URo+16(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        divsd   %xmm5, %xmm6
        movsd   %xmm6, USo+16(%rsp)
        movsd   URo+24(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        divsd   %xmm5, %xmm6
        movsd   %xmm6, USo+24(%rsp)
        movsd   URo+32(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        divsd   %xmm5, %xmm6
        movsd   S_PS(%rsp), %xmm7
        mulsd   S_QS(%rsp), %xmm7
        movsd   QM+32(%rsp), %xmm8
        mulsd   QM+8(%rsp), %xmm8
        subsd   %xmm8, %xmm7
        divsd   %xmm5, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, USo+32(%rsp)
        movsd   S_SR(%rsp), %xmm0
        leaq    FRo(%rsp), %rcx
        leaq    URo(%rsp), %rdx
.Lfinal:
        xorl    %eax, %eax
.Lfin_l:
        movsd   USo(%rsp,%rax), %xmm1
        subsd   (%rdx,%rax), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   (%rcx,%rax), %xmm1
        movsd   %xmm1, (%r15,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lfin_l
        jmp     .Lvisc

.Lcopy_FL:
        xorl    %eax, %eax
.LcfL_l:
        movsd   FLo(%rsp,%rax), %xmm4
        movsd   %xmm4, (%r15,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .LcfL_l
        jmp     .Lvisc
.Lcopy_FR:
        xorl    %eax, %eax
.LcfR_l:
        movsd   FRo(%rsp,%rax), %xmm4
        movsd   %xmm4, (%r15,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .LcfR_l
        jmp     .Lvisc
.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r15)
        movsd   %xmm0, 8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)

/* ------------------------ artificial viscosity ----------------------- */
.Lvisc:
        leaq    -56(%r12), %rdi                 /* a = &Q(c-1,0) */
        movq    %r12, %rsi                      /* b = &Q(c,0)   */
        movsd   8(%rdi), %xmm0
        subsd   8(%rsi), %xmm0                  /* d = -(b.vx - a.vx) */
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   S_CVISC(%rsp), %xmm0            /* avisc */
        /* ea */
        movsd   8(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   0(%rdi), %xmm4
        mulsd   .Lhalf(%rip), %xmm4
        mulsd   %xmm2, %xmm4
        addsd   48(%rdi), %xmm4                 /* ea */
        /* eb */
        movsd   8(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rsi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rsi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   0(%rsi), %xmm5
        mulsd   .Lhalf(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   48(%rsi), %xmm5                 /* eb */
        /* F[0] */
        movsd   0(%rdi), %xmm6
        subsd   0(%rsi), %xmm6
        mulsd   %xmm0, %xmm6
        addsd   0(%r15), %xmm6
        movsd   %xmm6, 0(%r15)
        /* F[1] */
        movsd   0(%rdi), %xmm6
        mulsd   8(%rdi), %xmm6
        movsd   0(%rsi), %xmm7
        mulsd   8(%rsi), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        addsd   8(%r15), %xmm6
        movsd   %xmm6, 8(%r15)
        /* F[2] */
        movsd   0(%rdi), %xmm6
        mulsd   16(%rdi), %xmm6
        movsd   0(%rsi), %xmm7
        mulsd   16(%rsi), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        addsd   16(%r15), %xmm6
        movsd   %xmm6, 16(%r15)
        /* F[3] */
        movsd   0(%rdi), %xmm6
        mulsd   24(%rdi), %xmm6
        movsd   0(%rsi), %xmm7
        mulsd   24(%rsi), %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        addsd   24(%r15), %xmm6
        movsd   %xmm6, 24(%r15)
        /* F[4] */
        subsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   32(%r15), %xmm4
        movsd   %xmm4, 32(%r15)

.Lnoflux:
        /* prevp = qp */
        movupd  QP+0(%rsp), %xmm0
        movupd  %xmm0, PREVP+0(%rsp)
        movupd  QP+16(%rsp), %xmm0
        movupd  %xmm0, PREVP+16(%rsp)
        movupd  QP+32(%rsp), %xmm0
        movupd  %xmm0, PREVP+32(%rsp)
        movsd   QP+48(%rsp), %xmm0
        movsd   %xmm0, PREVP+48(%rsp)

        addq    $56, %r12
        incq    %r13
        cmpq    %r14, %r13
        jle     .Lcell

        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

/* ============================ constants ============================= */
        .section .rodata
        .align  16
.Labs:  .quad   0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF
        .align  8
.Lzero:    .quad 0x0000000000000000        /* 0.0   */
.Lone:     .quad 0x3FF0000000000000        /* 1.0   */
.Lhalf:    .quad 0x3FE0000000000000        /* 0.5   */
.Ltwo:     .quad 0x4000000000000000        /* 2.0   */
.Lthree:   .quad 0x4008000000000000        /* 3.0   */
.Lfour:    .quad 0x4010000000000000        /* 4.0   */
.Lquarter: .quad 0x3FD0000000000000        /* 0.25  */
.Lc1312:   .quad 0x3FF1555555555555        /* 13.0/12.0 */
.Lc085:    .quad 0x3FEB333333333333        /* 0.85  */
.Lc075:    .quad 0x3FE8000000000000        /* 0.75  */
.Lc01s:    .quad 0x3FB9999999999998        /* 0.85 - 0.75 (folded, != 0.1) */
.Lc01:     .quad 0x3FB999999999999A        /* 0.1   */
.Lc03:     .quad 0x3FD3333333333333        /* 0.3   */
.Lc06:     .quad 0x3FE3333333333333        /* 0.6   */
.Lf13:     .quad 0x3FD5555555555555        /*  2.0/6.0 */
.Lfm76:    .quad 0xBFF2AAAAAAAAAAAB        /* -7.0/6.0 */
.Lf116:    .quad 0x3FFD555555555555        /* 11.0/6.0 */
.Lfm16:    .quad 0xBFC5555555555555        /* -1.0/6.0 */
.Lf56:     .quad 0x3FEAAAAAAAAAAAAB        /*  5.0/6.0 */
.Le99:     .double 1e-99
.Le36:     .double 1e-36
        .section .note.GNU-stack,"",@progbits
