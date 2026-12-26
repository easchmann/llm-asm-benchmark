/* ni_faceflux -- hybrid WENO/PPM reconstruction + approximate Riemann solver */
/* GNU as, AT&T syntax, x86-64 System V. Uses SSE2 only. */
    .text
    .globl  ni_faceflux
    .type   ni_faceflux, @function

/* stack frame offsets (relative to %rsp; internal helpers do not move %rsp) */
    .equ    PREV, 0        /* prevp[7] */
    .equ    QM,   56       /* qm[7] */
    .equ    QP,   112      /* qp[7] */
    .equ    UL,   168      /* ul[5] */
    .equ    UR,   208      /* ur[5] */
    .equ    FL,   248      /* fl[5] */
    .equ    FR,   288      /* fr[5] */
    .equ    US,   328      /* us[5] */
    .equ    FLUX, 368      /* saved flux ptr */
    .equ    HYB,  376      /* saved hybrid */
    .equ    TINY, 384      /* saved tiny */
    .equ    SD,   392      /* smalldens */
    .equ    SP,   400      /* smallpres */
    .equ    CV,   408      /* cvisc */
    .equ    CP1,  416      /* scratch cp1..cp3, cm1..cm3 */
    .equ    CP2,  424
    .equ    CP3,  432
    .equ    CM1,  440
    .equ    CM2,  448
    .equ    CM3,  456
    .equ    SLST, 464      /* saved sl */
    .equ    SRST, 472      /* saved sr */

/* rbx = q + 168 bytes, so Q(i,v) = [rbx + 56*i + 8*v] */
/* field offsets within a cell: DENS 0 VELX 8 VELY 16 VELZ 24 PRES 32 GAMC 40 RHOE 48 */

ni_faceflux:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $504, %rsp

    movq    %rsi, %rbx
    addq    $168, %rbx              /* rbx = q + 3 cells */
    movq    %r8,  %r12              /* flux */
    movq    %rdi, %rbp              /* n */
    movq    %rdx, %r14              /* shock */
    movq    %r8,  FLUX(%rsp)
    movq    %rcx, HYB(%rsp)         /* hybrid */
    movsd   %xmm0, TINY(%rsp)
    movsd   %xmm1, SD(%rsp)
    movsd   %xmm2, SP(%rsp)
    movsd   %xmm3, CV(%rsp)
    movq    $-1,  %r13              /* c = -1 */

.Lmain_loop:
    cmpq    %rbp, %r13
    jg      .Lmain_end              /* c > n -> done */
    movq    %r13, %rdi
    call    .Lflatten               /* xmm0 = f */
    movq    %r13, %rdi
    call    .Lrecon                 /* fills qm, qp */

    testq   %r13, %r13
    js      .Lmain_copy             /* c < 0 -> no flux */

    /* F = flux + 5*c */
    imul    $40, %r13, %rax
    lea     (%r12,%rax), %rcx

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movq    HYB(%rsp), %rax
    testq   %rax, %rax
    jz      .Lmain_nohll
    movq    (%r14,%r13,8), %rax
    orq     8(%r14,%r13,8), %rax
    testq   %rax, %rax
    jz      .Lmain_nohll
    movl    $1, %edx
    jmp     .Lmain_hlldone
.Lmain_nohll:
    xorl    %edx, %edx
.Lmain_hlldone:
    lea     PREV(%rsp), %rdi        /* L = prevp */
    lea     QM(%rsp), %rsi          /* R = qm */
    movsd   TINY(%rsp), %xmm0
    call    .Lriemann               /* F in %rcx */

    /* artificial viscosity if cvisc != 0 */
    movsd   CV(%rsp), %xmm0
    comisd  .Lc_zero(%rip), %xmm0
    jz      .Lmain_copy

    imul    $56, %r13, %rax
    lea     (%rbx,%rax), %rdx       /* &Q(c,0) */
    lea     -56(%rbx,%rax), %rdi    /* a = &Q(c-1,0) */
    lea     UL(%rsp), %rsi
    call    .Lcons                  /* ua */
    movq    %rdx, %rdi              /* b = &Q(c,0) */
    lea     UR(%rsp), %rsi
    call    .Lcons                  /* ub */
    movsd   CV(%rsp), %xmm1
    movsd   -48(%rdx), %xmm0        /* a[VELX] */
    subsd   8(%rdx), %xmm0          /* - b[VELX] */
    pxor    %xmm2, %xmm2
    maxsd   %xmm2, %xmm0            /* max(d, 0) */
    mulsd   %xmm1, %xmm0            /* nu */
    xorl    %eax, %eax
.Lmain_vloop:
    movsd   UL(%rsp,%rax), %xmm1
    subsd   UR(%rsp,%rax), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rcx,%rax), %xmm1
    movsd   %xmm1, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lmain_vloop

.Lmain_copy:
    xorl    %eax, %eax              /* prevp[v] = qp[v] */
.Lmain_cloop:
    movsd   QP(%rsp,%rax), %xmm0
    movsd   %xmm0, PREV(%rsp,%rax)
    addq    $8, %rax
    cmpq    $56, %rax
    jb      .Lmain_cloop
    incq    %r13
    jmp     .Lmain_loop

.Lmain_end:
    add     $504, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/* ---------------------------------------------------------------- flattening */
/* in: %rdi = c, out: %xmm0 = f */
.Lflatten:
    imul    $56, %rdi, %r10
    movsd   88(%rbx,%r10), %xmm0    /* Q(c+1,PRES) */
    subsd   -24(%rbx,%r10), %xmm0   /* - Q(c-1,PRES) */
    movsd   144(%rbx,%r10), %xmm1   /* Q(c+2,PRES) */
    subsd   -80(%rbx,%r10), %xmm1   /* - Q(c-2,PRES) */
    andpd   .Lc_abs(%rip), %xmm0    /* |dp| */
    andpd   .Lc_abs(%rip), %xmm1    /* |dp2| */
    movsd   %xmm0, %xmm7            /* keep |dp| for z */
    maxsd   .Lc_1e99(%rip), %xmm1
    divsd   %xmm1, %xmm0            /* b = |dp| / max(|dp2|, 1e-99) */
    movsd   40(%rbx,%r10), %xmm2    /* GAMC */
    mulsd   32(%rbx,%r10), %xmm2    /* * PRES */
    movsd   %xmm7, %xmm3
    divsd   %xmm2, %xmm3            /* z = |dp| / (GAMC * PRES) */
    movsd   .Lc_085(%rip), %xmm4
    subsd   %xmm0, %xmm4
    divsd   .Lc_010(%rip), %xmm4
    minsd   .Lc_one(%rip), %xmm4
    maxsd   .Lc_zero(%rip), %xmm4   /* a */
    movsd   .Lc_one(%rip), %xmm5    /* f = 1.0 */
    movsd   64(%rbx,%r10), %xmm6    /* Q(c+1,VELX) */
    comisd  8(%rbx,%r10), %xmm6     /* < Q(c,VELX) ? */
    jae     .Lflat_skip
    movsd   .Lc_075(%rip), %xmm6
    subsd   %xmm3, %xmm6
    divsd   .Lc_050(%rip), %xmm6
    minsd   .Lc_one(%rip), %xmm6    /* fz */
    maxsd   %xmm6, %xmm4            /* f = a > fz ? a : fz */
    movsd   %xmm4, %xmm5
.Lflat_skip:
    minsd   .Lc_one(%rip), %xmm5
    movsd   %xmm5, %xmm0
    ret

/* -------------------------------------------------------------- reconstruct */
/* in: %rdi = c, %xmm0 = f; writes qm (QM), qp (QP) */
.Lrecon:
    movsd   %xmm0, %xmm8            /* f */
    imul    $56, %rdi, %r10
    addq    %rbx, %r10              /* &Q(c,0) */
    xorl    %ecx, %ecx
.Lrec_loop:
    movsd   -112(%r10,%rcx,8), %xmm0    /* s0 */
    movsd   -56(%r10,%rcx,8),  %xmm1    /* s1 */
    movsd   (%r10,%rcx,8),     %xmm2    /* s2 */
    movsd   56(%r10,%rcx,8),   %xmm3    /* s3 */
    movsd   112(%r10,%rcx,8),  %xmm4    /* s4 */
    /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc_seven(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_eleven(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_six(%rip), %xmm5
    movsd   %xmm5, CP1(%rsp)
    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   %xmm2, %xmm5
    mulsd   .Lc_five(%rip), %xmm5
    subsd   %xmm1, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_six(%rip), %xmm5
    movsd   %xmm5, CP2(%rsp)
    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   %xmm2, %xmm5
    addsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   .Lc_five(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   .Lc_six(%rip), %xmm5
    movsd   %xmm5, CP3(%rsp)
    /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   %xmm1, %xmm5
    mulsd   .Lc_five(%rip), %xmm5
    subsd   %xmm0, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_six(%rip), %xmm5
    movsd   %xmm5, CM1(%rsp)
    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_five(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    divsd   .Lc_six(%rip), %xmm5
    movsd   %xmm5, CM2(%rsp)
    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   %xmm2, %xmm5
    mulsd   .Lc_eleven(%rip), %xmm5
    movsd   %xmm3, %xmm6
    mulsd   .Lc_seven(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_six(%rip), %xmm5
    movsd   %xmm5, CM3(%rsp)
    /* b1 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5            /* s0 - 2 s1 */
    addsd   %xmm2, %xmm5            /* t */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_1312(%rip), %xmm5
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7            /* 4 s1 */
    subsd   %xmm7, %xmm6            /* s0 - 4 s1 */
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm2, %xmm7            /* 3 s2 */
    addsd   %xmm7, %xmm6            /* u */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_025(%rip), %xmm6
    addsd   %xmm6, %xmm5            /* b1 */
    /* b2 */
    movsd   %xmm1, %xmm6
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm6            /* s1 - 2 s2 */
    addsd   %xmm3, %xmm6            /* t */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_1312(%rip), %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7            /* u */
    mulsd   %xmm7, %xmm7
    mulsd   .Lc_025(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* b2 */
    /* b3 */
    movsd   %xmm2, %xmm9
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm9            /* s2 - 2 s3 */
    addsd   %xmm4, %xmm9            /* t */
    mulsd   %xmm9, %xmm9
    mulsd   .Lc_1312(%rip), %xmm9
    movsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm10
    addsd   %xmm2, %xmm10           /* 3 s2 */
    movsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm11          /* 4 s3 */
    subsd   %xmm11, %xmm10
    addsd   %xmm4, %xmm10           /* u */
    mulsd   %xmm10, %xmm10
    mulsd   .Lc_025(%rip), %xmm10
    addsd   %xmm10, %xmm9           /* b3 */
    /* tau = |b1 - b3| */
    movsd   %xmm5, %xmm10
    subsd   %xmm9, %xmm10
    andpd   .Lc_abs(%rip), %xmm10
    /* b1p = 1 + tau/(b1 + 1e-36) */
    addsd   .Lc_1e36(%rip), %xmm5
    movsd   %xmm10, %xmm12
    divsd   %xmm5, %xmm12
    addsd   .Lc_one(%rip), %xmm12
    /* b2p */
    addsd   .Lc_1e36(%rip), %xmm6
    movsd   %xmm10, %xmm13
    divsd   %xmm6, %xmm13
    addsd   .Lc_one(%rip), %xmm13
    /* b3p */
    addsd   .Lc_1e36(%rip), %xmm9
    movsd   %xmm10, %xmm14
    divsd   %xmm9, %xmm14
    addsd   .Lc_one(%rip), %xmm14
    /* positive-side weights */
    movsd   %xmm12, %xmm5
    mulsd   .Lc_01(%rip), %xmm5
    movsd   %xmm13, %xmm6
    mulsd   .Lc_06(%rip), %xmm6
    movsd   %xmm14, %xmm7
    mulsd   .Lc_03(%rip), %xmm7
    movsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9            /* sum */
    movsd   %xmm5, %xmm10
    divsd   %xmm9, %xmm10
    mulsd   CP1(%rsp), %xmm10
    movsd   %xmm6, %xmm11
    divsd   %xmm9, %xmm11
    mulsd   CP2(%rsp), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm7, %xmm11
    divsd   %xmm9, %xmm11
    mulsd   CP3(%rsp), %xmm11
    addsd   %xmm11, %xmm10          /* up */
    /* minus-side weights */
    movsd   %xmm12, %xmm5
    mulsd   .Lc_03(%rip), %xmm5
    movsd   %xmm13, %xmm6
    mulsd   .Lc_06(%rip), %xmm6
    movsd   %xmm14, %xmm7
    mulsd   .Lc_01(%rip), %xmm7
    movsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9            /* sum */
    movsd   %xmm5, %xmm11
    divsd   %xmm9, %xmm11
    mulsd   CM1(%rsp), %xmm11
    movsd   %xmm6, %xmm12
    divsd   %xmm9, %xmm12
    mulsd   CM2(%rsp), %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm7, %xmm12
    divsd   %xmm9, %xmm12
    mulsd   CM3(%rsp), %xmm12
    addsd   %xmm12, %xmm11          /* um */
    /* um = f*um + (1-f)*s2 ; up = f*up + (1-f)*s2 */
    mulsd   %xmm8, %xmm11
    mulsd   %xmm8, %xmm10
    movsd   .Lc_one(%rip), %xmm12
    subsd   %xmm8, %xmm12           /* 1 - f */
    movsd   %xmm2, %xmm13
    mulsd   %xmm12, %xmm13
    addsd   %xmm13, %xmm11          /* um */
    movsd   %xmm2, %xmm13
    mulsd   %xmm12, %xmm13
    addsd   %xmm13, %xmm10          /* up */
    /* limiter test: if (up - s2)*(s2 - um) <= 0 then um = up = s2 */
    movsd   %xmm10, %xmm6
    subsd   %xmm2, %xmm6
    movsd   %xmm2, %xmm7
    subsd   %xmm11, %xmm7
    mulsd   %xmm7, %xmm6
    comisd  .Lc_zero(%rip), %xmm6
    ja      .Lrec_keep
    movsd   %xmm2, %xmm11
    movsd   %xmm2, %xmm10
.Lrec_keep:
    movsd   %xmm11, QM(%rsp,%rcx,8)
    movsd   %xmm10, QP(%rsp,%rcx,8)
    incq    %rcx
    cmpq    $7, %rcx
    jb      .Lrec_loop
    /* floors */
    movsd   SD(%rsp), %xmm0
    movsd   QM(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lrec_f2
    movsd   %xmm0, QM(%rsp)
.Lrec_f2:
    movsd   SP(%rsp), %xmm2
    movsd   QM+32(%rsp), %xmm1
    comisd  %xmm2, %xmm1
    jae     .Lrec_f3
    movsd   %xmm2, QM+32(%rsp)
.Lrec_f3:
    movsd   QP(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lrec_f4
    movsd   %xmm0, QP(%rsp)
.Lrec_f4:
    movsd   QP+32(%rsp), %xmm1
    comisd  %xmm2, %xmm1
    jae     .Lrec_f5
    movsd   %xmm2, QP+32(%rsp)
.Lrec_f5:
    ret

/* ------------------------------------------------------------------- cons */
/* in: %rdi = prim(7), %rsi = u(5) */
.Lcons:
    movsd   (%rdi), %xmm0           /* rho */
    movsd   %xmm0, (%rsi)
    movsd   8(%rdi), %xmm1          /* vx */
    movsd   16(%rdi), %xmm2         /* vy */
    movsd   24(%rdi), %xmm3         /* vz */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rsi)
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%rsi)
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, 24(%rsi)
    movsd   8(%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%rdi), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   24(%rdi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   .Lc_05(%rip), %xmm0     /* 0.5*rho */
    mulsd   %xmm0, %xmm1
    addsd   48(%rdi), %xmm1         /* + rhoE */
    movsd   %xmm1, 32(%rsi)
    ret

/* ------------------------------------------------------------------- phys */
/* in: %rdi = prim(7), %rsi = u(5), %rdx = f(5) */
.Lphys:
    movsd   8(%rdi), %xmm0          /* un */
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)
    movsd   8(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rdx)
    movsd   16(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rdx)
    movsd   24(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rdx)
    movsd   32(%rsi), %xmm1
    addsd   32(%rdi), %xmm1         /* u4 + pres */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rdx)         /* f4 */
    movsd   8(%rdx), %xmm1
    addsd   32(%rdi), %xmm1         /* f1 += pres */
    movsd   %xmm1, 8(%rdx)
    ret

/* ------------------------------------------------------------------- star */
/* in: %rdi = prim(7), %rsi = u(5), %rdx = us(5), */
/*     %xmm0 = bound, %xmm1 = contact, %xmm2 = pstar */
.Lstar:
    movsd   8(%rdi), %xmm3          /* un */
    movsd   %xmm0, %xmm4            /* bound */
    subsd   %xmm3, %xmm0            /* numer */
    movsd   %xmm0, %xmm6
    subsd   %xmm1, %xmm4            /* denom */
    movsd   (%rdi), %xmm5
    mulsd   %xmm6, %xmm5
    divsd   %xmm4, %xmm5
    movsd   %xmm5, (%rdx)           /* us0 */
    movsd   16(%rsi), %xmm5
    mulsd   %xmm6, %xmm5
    divsd   %xmm4, %xmm5
    movsd   %xmm5, 16(%rdx)         /* us2 */
    movsd   24(%rsi), %xmm5
    mulsd   %xmm6, %xmm5
    divsd   %xmm4, %xmm5
    movsd   %xmm5, 24(%rdx)         /* us3 */
    movsd   (%rdx), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 8(%rdx)          /* us1 */
    movsd   32(%rsi), %xmm5
    mulsd   %xmm6, %xmm5            /* u4*numer */
    movsd   %xmm2, %xmm7
    mulsd   %xmm1, %xmm7            /* pstar*contact */
    addsd   %xmm7, %xmm5
    movsd   32(%rdi), %xmm7
    mulsd   %xmm3, %xmm7            /* pres*un */
    subsd   %xmm7, %xmm5
    divsd   %xmm4, %xmm5
    movsd   %xmm5, 32(%rdx)         /* us4 */
    ret

/* ----------------------------------------------------------------- riemann */
/* in: %rdi = &L(7), %rsi = &R(7), %edx = hll, %xmm0 = tiny, %rcx = &F(5) */
.Lriemann:
    movq    %rdi, %r8
    movq    %rsi, %r9
    movl    %edx, %r10d

    /* m = min(Ldens, Rdens, Lpres, Rpres) */
    movsd   (%rdi), %xmm1
    minsd   (%rsi), %xmm1
    minsd   32(%rdi), %xmm1
    minsd   32(%rsi), %xmm1
    comisd  %xmm0, %xmm1            /* m < tiny ? */
    jb      .Lri_zero

    lea     UL(%rsp), %rsi
    call    .Lcons                  /* ul  (%rdi still &L) */
    movq    %r9, %rdi
    lea     UR(%rsp), %rsi
    call    .Lcons                  /* ur */
    movq    %r8, %rdi
    lea     UL(%rsp), %rsi
    lea     FL(%rsp), %rdx
    call    .Lphys                  /* fl */
    movq    %r9, %rdi
    lea     UR(%rsp), %rsi
    lea     FR(%rsp), %rdx
    call    .Lphys                  /* fr */

    /* wave speeds */
    movsd   40(%r8), %xmm0
    mulsd   32(%r8), %xmm0
    divsd   (%r8), %xmm0
    sqrtsd  %xmm0, %xmm0            /* al */
    movsd   40(%r9), %xmm1
    mulsd   32(%r9), %xmm1
    divsd   (%r9), %xmm1
    sqrtsd  %xmm1, %xmm1            /* ar */
    movsd   8(%r8), %xmm2
    subsd   %xmm0, %xmm2
    movsd   8(%r9), %xmm3
    subsd   %xmm1, %xmm3
    minsd   %xmm3, %xmm2            /* sl */
    movsd   8(%r8), %xmm4
    addsd   %xmm0, %xmm4
    movsd   8(%r9), %xmm5
    addsd   %xmm1, %xmm5
    maxsd   %xmm5, %xmm4            /* sr */

    testl   %r10d, %r10d
    jz      .Lri_hllc

    /* ---- HLL */
    comisd  .Lc_zero(%rip), %xmm2   /* sl > 0 ? */
    ja      .Lri_take_fl
    comisd  .Lc_zero(%rip), %xmm4   /* sr < 0 ? */
    jb      .Lri_take_fr
    movsd   %xmm4, %xmm5
    mulsd   %xmm2, %xmm5            /* sr*sl */
    movsd   %xmm4, %xmm6
    subsd   %xmm2, %xmm6            /* sr - sl */
    xorl    %eax, %eax
.Lri_hll_loop:
    movsd   FL(%rsp,%rax), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   FR(%rsp,%rax), %xmm1
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR(%rsp,%rax), %xmm1
    subsd   UL(%rsp,%rax), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lri_hll_loop
    ret

    /* ---- HLLC */
.Lri_hllc:
    movsd   %xmm2, SLST(%rsp)
    movsd   %xmm4, SRST(%rsp)
    comisd  .Lc_zero(%rip), %xmm2   /* sl >= 0 ? */
    jae     .Lri_take_fl
    comisd  .Lc_zero(%rip), %xmm4   /* sr < 0 ? */
    jb      .Lri_take_fr
    /* lm = Ldens*(sl - Lvel); rm = Rdens*(sr - Rvel) */
    movsd   (%r8), %xmm5
    movsd   %xmm2, %xmm6
    subsd   8(%r8), %xmm6
    mulsd   %xmm6, %xmm5            /* lm */
    movsd   (%r9), %xmm7
    movsd   %xmm4, %xmm6
    subsd   8(%r9), %xmm6
    mulsd   %xmm6, %xmm7            /* rm */
    /* contact = (rm*Rvel - lm*Lvel + Lpres - Rpres)/(rm - lm) */
    movsd   %xmm7, %xmm0
    mulsd   8(%r9), %xmm0
    movsd   %xmm5, %xmm1
    mulsd   8(%r8), %xmm1
    subsd   %xmm1, %xmm0
    addsd   32(%r8), %xmm0
    subsd   32(%r9), %xmm0
    movsd   %xmm7, %xmm1
    subsd   %xmm5, %xmm1
    divsd   %xmm1, %xmm0            /* contact */
    /* pstar = lm*(contact - Lvel) + Lpres */
    movsd   %xmm0, %xmm1
    subsd   8(%r8), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   32(%r8), %xmm1          /* pstar */
    comisd  .Lc_zero(%rip), %xmm0   /* contact >= 0 ? */
    jb      .Lri_right
    /* star state from left */
    movsd   %xmm1, %xmm2            /* pstar */
    movsd   %xmm0, %xmm1            /* contact */
    movsd   SLST(%rsp), %xmm0       /* bound = sl */
    movq    %r8, %rdi
    lea     UL(%rsp), %rsi
    lea     US(%rsp), %rdx
    call    .Lstar
    movsd   SLST(%rsp), %xmm1       /* sl */
    xorl    %eax, %eax
.Lri_fL_loop:
    movsd   US(%rsp,%rax), %xmm0
    subsd   UL(%rsp,%rax), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   FL(%rsp,%rax), %xmm0
    movsd   %xmm0, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lri_fL_loop
    ret
.Lri_right:
    /* star state from right */
    movsd   %xmm1, %xmm2            /* pstar */
    movsd   %xmm0, %xmm1            /* contact */
    movsd   SRST(%rsp), %xmm0       /* bound = sr */
    movq    %r9, %rdi
    lea     UR(%rsp), %rsi
    lea     US(%rsp), %rdx
    call    .Lstar
    movsd   SRST(%rsp), %xmm1       /* sr */
    xorl    %eax, %eax
.Lri_fR_loop:
    movsd   US(%rsp,%rax), %xmm0
    subsd   UR(%rsp,%rax), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   FR(%rsp,%rax), %xmm0
    movsd   %xmm0, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lri_fR_loop
    ret

.Lri_take_fl:
    xorl    %eax, %eax
.Lri_cfl:
    movsd   FL(%rsp,%rax), %xmm0
    movsd   %xmm0, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lri_cfl
    ret
.Lri_take_fr:
    xorl    %eax, %eax
.Lri_cfr:
    movsd   FR(%rsp,%rax), %xmm0
    movsd   %xmm0, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lri_cfr
    ret
.Lri_zero:
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   %xmm0, 8(%rcx)
    movsd   %xmm0, 16(%rcx)
    movsd   %xmm0, 24(%rcx)
    movsd   %xmm0, 32(%rcx)
    ret

    .size   ni_faceflux, .-ni_faceflux

/* ----------------------------------------------------------------- constants */
    .section .rodata
    .align 16
.Lc_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lc_zero:   .double 0.0
.Lc_one:    .double 1.0
.Lc_five:   .double 5.0
.Lc_six:    .double 6.0
.Lc_seven:  .double 7.0
.Lc_eleven: .double 11.0
.Lc_1312:   .double 1.0833333333333333
.Lc_025:    .double 0.25
.Lc_05:     .double 0.5
.Lc_01:     .double 0.1
.Lc_06:     .double 0.6
.Lc_03:     .double 0.3
.Lc_085:    .double 0.85
.Lc_010:    .double 0.10
.Lc_075:    .double 0.75
.Lc_050:    .double 0.50
.Lc_1e36:   .double 1e-36
.Lc_1e99:   .double 1e-99

    .section .note.GNU-stack,"",@progbits
