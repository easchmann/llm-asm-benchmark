/* ni_faceflux: WENO reconstruction + HLL/HLLC Riemann flux, x86-64 SysV */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

/* ---- stack frame layout (offsets from %rbp) ---------------------------- */
        .equ    PREVP,   -112           /* 7 doubles  */
        .equ    QM,      -176           /* 7 doubles  */
        .equ    QP,      -240           /* 7 doubles  */
        .equ    UL,      -280           /* 5 doubles  */
        .equ    UR,      -320           /* 5 doubles  */
        .equ    FL,      -360           /* 5 doubles  */
        .equ    FR,      -400           /* 5 doubles  */
        .equ    US,      -440           /* 5 doubles  */
        .equ    SVTINY,  -448
        .equ    SVSDENS, -456
        .equ    SVSPRES, -464
        .equ    SVCVISC, -472

/* ---- cons(q,u):  u <- conserved state of primitive state at \src ------- */
        .macro  CONSM src, dst
        movsd   (\src), %xmm0                   /* d */
        movsd   %xmm0, \dst+0(%rbp)
        movsd   8(\src), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \dst+8(%rbp)
        movsd   16(\src), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, \dst+16(%rbp)
        movsd   24(\src), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, \dst+24(%rbp)
        movsd   8(\src), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(\src), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(\src), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4                    /* v2 */
        mulsd   .LChalf(%rip), %xmm0            /* 0.5*d */
        mulsd   %xmm0, %xmm4
        addsd   48(\src), %xmm4
        movsd   %xmm4, \dst+32(%rbp)
        .endm

/* ---- phys(q,u,f) ------------------------------------------------------- */
        .macro  PHYSM src, uoff, foff
        movsd   8(\src), %xmm7                  /* un */
        movsd   \uoff+0(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   %xmm0, \foff+0(%rbp)
        movsd   \uoff+8(%rbp), %xmm1
        mulsd   %xmm7, %xmm1
        addsd   32(\src), %xmm1
        movsd   %xmm1, \foff+8(%rbp)
        movsd   \uoff+16(%rbp), %xmm2
        mulsd   %xmm7, %xmm2
        movsd   %xmm2, \foff+16(%rbp)
        movsd   \uoff+24(%rbp), %xmm3
        mulsd   %xmm7, %xmm3
        movsd   %xmm3, \foff+24(%rbp)
        movsd   \uoff+32(%rbp), %xmm4
        addsd   32(\src), %xmm4
        mulsd   %xmm7, %xmm4
        movsd   %xmm4, \foff+32(%rbp)
        .endm

/* ======================================================================= */
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $432, %rsp

        movsd   %xmm0, SVTINY(%rbp)
        movsd   %xmm1, SVSDENS(%rbp)
        movsd   %xmm2, SVSPRES(%rbp)
        movsd   %xmm3, SVCVISC(%rbp)

        /* rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux */
        movq    $-1, %rbx                       /* c = -1 */
        leaq    112(%rsi), %r9                  /* &Q(c,0) */

/* ----------------------------------------------------------------------- */
.Lcell:
        /* ---------------- flattening(q,c) -> xmm15 = f ----------------- */
        movsd   88(%r9), %xmm0
        subsd   -24(%r9), %xmm0
        andpd   .LCabs(%rip), %xmm0             /* dp  */
        movsd   144(%r9), %xmm1
        subsd   -80(%r9), %xmm1
        andpd   .LCabs(%rip), %xmm1             /* dp2 */
        maxsd   .LC1em99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    /* b */
        movsd   40(%r9), %xmm3
        mulsd   32(%r9), %xmm3
        divsd   %xmm3, %xmm0                    /* z */
        movsd   .LC085(%rip), %xmm4
        subsd   %xmm2, %xmm4
        divsd   .LC01(%rip), %xmm4
        minsd   .LCone(%rip), %xmm4
        xorpd   %xmm5, %xmm5
        maxsd   %xmm5, %xmm4                    /* a */
        movsd   .LCone(%rip), %xmm15            /* f = 1.0 */
        movsd   64(%r9), %xmm6
        comisd  8(%r9), %xmm6
        jnb     .Lnoflat
        movsd   .LC075(%rip), %xmm7
        subsd   %xmm0, %xmm7
        divsd   .LChalf(%rip), %xmm7
        minsd   .LCone(%rip), %xmm7             /* fz */
        movapd  %xmm4, %xmm15
        maxsd   %xmm7, %xmm15                   /* f = max(a,fz) */
.Lnoflat:
        minsd   .LCone(%rip), %xmm15            /* f */
        movsd   .LCone(%rip), %xmm14
        subsd   %xmm15, %xmm14                  /* 1-f */

        /* ---------------- reconstruct ---------------------------------- */
        leaq    -112(%r9), %r10                 /* &Q(c-2,0) */
        xorl    %r11d, %r11d
.Lrecv:
        movsd   (%r10,%r11), %xmm0              /* s0 */
        movsd   56(%r10,%r11), %xmm1            /* s1 */
        movsd   112(%r10,%r11), %xmm2           /* s2 */
        movsd   168(%r10,%r11), %xmm3           /* s3 */
        movsd   224(%r10,%r11), %xmm4           /* s4 */

        /* b1 */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC13_12(%rip), %xmm6
        movapd  %xmm1, %xmm7
        mulsd   .LCfour(%rip), %xmm7
        movapd  %xmm0, %xmm8
        subsd   %xmm7, %xmm8
        movapd  %xmm2, %xmm7
        mulsd   .LCthree(%rip), %xmm7
        addsd   %xmm7, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LCquarter(%rip), %xmm8
        addsd   %xmm8, %xmm6
        movapd  %xmm6, %xmm10                   /* b1 */
        /* b2 */
        movapd  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC13_12(%rip), %xmm6
        movapd  %xmm1, %xmm8
        subsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LCquarter(%rip), %xmm8
        addsd   %xmm8, %xmm6
        movapd  %xmm6, %xmm11                   /* b2 */
        /* b3 */
        movapd  %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC13_12(%rip), %xmm6
        movapd  %xmm2, %xmm8
        mulsd   .LCthree(%rip), %xmm8
        movapd  %xmm3, %xmm7
        mulsd   .LCfour(%rip), %xmm7
        subsd   %xmm7, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LCquarter(%rip), %xmm8
        addsd   %xmm8, %xmm6
        movapd  %xmm6, %xmm12                   /* b3 */
        /* tau */
        movapd  %xmm10, %xmm13
        subsd   %xmm12, %xmm13
        andpd   .LCabs(%rip), %xmm13            /* tau */
        addsd   .LC1em36(%rip), %xmm10
        addsd   .LC1em36(%rip), %xmm11
        addsd   .LC1em36(%rip), %xmm12
        movapd  %xmm13, %xmm5
        divsd   %xmm10, %xmm5
        addsd   .LCone(%rip), %xmm5             /* b1' */
        movapd  %xmm13, %xmm6
        divsd   %xmm11, %xmm6
        addsd   .LCone(%rip), %xmm6             /* b2' */
        divsd   %xmm12, %xmm13
        addsd   .LCone(%rip), %xmm13            /* b3' */

        /* ---- up ---- */
        movapd  %xmm5, %xmm7
        mulsd   .LC01(%rip), %xmm7
        movapd  %xmm6, %xmm8
        mulsd   .LC06(%rip), %xmm8
        movapd  %xmm13, %xmm9
        mulsd   .LC03(%rip), %xmm9
        movapd  %xmm7, %xmm10
        addsd   %xmm8, %xmm10
        addsd   %xmm9, %xmm10                   /* sum */
        divsd   %xmm10, %xmm7
        divsd   %xmm10, %xmm8
        divsd   %xmm10, %xmm9
        /* cp1 */
        movapd  %xmm0, %xmm11
        addsd   %xmm11, %xmm11
        movapd  %xmm1, %xmm12
        mulsd   .LCseven(%rip), %xmm12
        subsd   %xmm12, %xmm11
        movapd  %xmm2, %xmm12
        mulsd   .LCeleven(%rip), %xmm12
        addsd   %xmm12, %xmm11
        divsd   .LCsix(%rip), %xmm11
        mulsd   %xmm7, %xmm11
        /* cp2 */
        movapd  %xmm2, %xmm12
        mulsd   .LCfive(%rip), %xmm12
        subsd   %xmm1, %xmm12
        movapd  %xmm3, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm12
        divsd   .LCsix(%rip), %xmm12
        mulsd   %xmm8, %xmm12
        addsd   %xmm12, %xmm11
        /* cp3 */
        movapd  %xmm2, %xmm12
        addsd   %xmm12, %xmm12
        movapd  %xmm3, %xmm10
        mulsd   .LCfive(%rip), %xmm10
        addsd   %xmm10, %xmm12
        subsd   %xmm4, %xmm12
        divsd   .LCsix(%rip), %xmm12
        mulsd   %xmm9, %xmm12
        addsd   %xmm12, %xmm11                  /* up (raw) */

        /* ---- um ---- */
        movapd  %xmm5, %xmm7
        mulsd   .LC03(%rip), %xmm7
        movapd  %xmm6, %xmm8
        mulsd   .LC06(%rip), %xmm8
        movapd  %xmm13, %xmm9
        mulsd   .LC01(%rip), %xmm9
        movapd  %xmm7, %xmm10
        addsd   %xmm8, %xmm10
        addsd   %xmm9, %xmm10
        divsd   %xmm10, %xmm7
        divsd   %xmm10, %xmm8
        divsd   %xmm10, %xmm9
        /* cm1 */
        movapd  %xmm1, %xmm13
        mulsd   .LCfive(%rip), %xmm13
        subsd   %xmm0, %xmm13
        movapd  %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm13
        divsd   .LCsix(%rip), %xmm13
        mulsd   %xmm7, %xmm13
        /* cm2 */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .LCfive(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        divsd   .LCsix(%rip), %xmm5
        mulsd   %xmm8, %xmm5
        addsd   %xmm5, %xmm13
        /* cm3 */
        movapd  %xmm2, %xmm5
        mulsd   .LCeleven(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .LCseven(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        addsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        divsd   .LCsix(%rip), %xmm5
        mulsd   %xmm9, %xmm5
        addsd   %xmm5, %xmm13                   /* um (raw) */

        /* flattening blend */
        mulsd   %xmm15, %xmm13
        movapd  %xmm14, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm13                   /* um */
        mulsd   %xmm15, %xmm11
        movapd  %xmm14, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm11                   /* up */
        /* monotonicity check */
        movapd  %xmm11, %xmm5
        subsd   %xmm2, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm13, %xmm6
        mulsd   %xmm6, %xmm5
        xorpd   %xmm7, %xmm7
        comisd  %xmm7, %xmm5
        ja      .Lmono
        movapd  %xmm2, %xmm13
        movapd  %xmm2, %xmm11
.Lmono:
        movsd   %xmm13, QM(%rbp,%r11)
        movsd   %xmm11, QP(%rbp,%r11)
        addq    $8, %r11
        cmpq    $56, %r11
        jne     .Lrecv

        /* floors */
        movsd   QM+0(%rbp), %xmm0
        maxsd   SVSDENS(%rbp), %xmm0
        movsd   %xmm0, QM+0(%rbp)
        movsd   QM+32(%rbp), %xmm0
        maxsd   SVSPRES(%rbp), %xmm0
        movsd   %xmm0, QM+32(%rbp)
        movsd   QP+0(%rbp), %xmm0
        maxsd   SVSDENS(%rbp), %xmm0
        movsd   %xmm0, QP+0(%rbp)
        movsd   QP+32(%rbp), %xmm0
        maxsd   SVSPRES(%rbp), %xmm0
        movsd   %xmm0, QP+32(%rbp)

        testq   %rbx, %rbx
        js      .Lnoflux

        /* ---------------- flux through face c -------------------------- */
        leaq    PREVP(%rbp), %r13               /* L */
        leaq    QM(%rbp), %r14                  /* R */
        imulq   $40, %rbx, %r15
        addq    %r8, %r15                       /* F */

        xorl    %eax, %eax
        testq   %rcx, %rcx
        je      .Lhllok
        cmpq    $0, (%rdx,%rbx,8)
        jne     .Lhll1
        cmpq    $0, 8(%rdx,%rbx,8)
        je      .Lhllok
.Lhll1:
        movl    $1, %eax
.Lhllok:
        movl    %eax, %r12d                     /* hll */

        /* small-state test */
        movsd   (%r13), %xmm0
        minsd   (%r14), %xmm0
        minsd   32(%r13), %xmm0
        minsd   32(%r14), %xmm0
        comisd  SVTINY(%rbp), %xmm0
        jnb     .Lnotsmall
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r15)
        movsd   %xmm0, 8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)
        jmp     .Lafterriemann
.Lnotsmall:
        movsd   40(%r13), %xmm0
        mulsd   32(%r13), %xmm0
        divsd   (%r13), %xmm0
        sqrtsd  %xmm0, %xmm0                    /* al */
        movsd   40(%r14), %xmm1
        mulsd   32(%r14), %xmm1
        divsd   (%r14), %xmm1
        sqrtsd  %xmm1, %xmm1                    /* ar */
        movsd   8(%r13), %xmm8
        subsd   %xmm0, %xmm8
        movsd   8(%r14), %xmm2
        subsd   %xmm1, %xmm2
        minsd   %xmm2, %xmm8                    /* sl */
        movsd   8(%r13), %xmm9
        addsd   %xmm0, %xmm9
        movsd   8(%r14), %xmm2
        addsd   %xmm1, %xmm2
        maxsd   %xmm2, %xmm9                    /* sr */

        CONSM   %r13, UL
        CONSM   %r14, UR
        PHYSM   %r13, UL, FL
        PHYSM   %r14, UR, FR

        testl   %r12d, %r12d
        je      .Lhllc

        /* ---- HLL ---- */
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm8
        ja      .Lcopyfl
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm9
        jb      .Lcopyfr
        movapd  %xmm9, %xmm10
        subsd   %xmm8, %xmm10                   /* sr-sl */
        movapd  %xmm9, %xmm11
        mulsd   %xmm8, %xmm11                   /* sr*sl */
        xorl    %r11d, %r11d
.Lhllavg:
        movsd   FL(%rbp,%r11), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   FR(%rbp,%r11), %xmm1
        mulsd   %xmm8, %xmm1
        subsd   %xmm1, %xmm0
        movsd   UR(%rbp,%r11), %xmm2
        subsd   UL(%rbp,%r11), %xmm2
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, (%r15,%r11)
        addq    $8, %r11
        cmpq    $40, %r11
        jne     .Lhllavg
        jmp     .Lafterriemann

        /* ---- HLLC ---- */
.Lhllc:
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm8
        jae     .Lcopyfl
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm9
        jb      .Lcopyfr
        movapd  %xmm8, %xmm10
        subsd   8(%r13), %xmm10
        mulsd   (%r13), %xmm10                  /* lm */
        movapd  %xmm9, %xmm11
        subsd   8(%r14), %xmm11
        mulsd   (%r14), %xmm11                  /* rm */
        movapd  %xmm11, %xmm0
        mulsd   8(%r14), %xmm0
        movapd  %xmm10, %xmm1
        mulsd   8(%r13), %xmm1
        subsd   %xmm1, %xmm0
        addsd   32(%r13), %xmm0
        subsd   32(%r14), %xmm0
        movapd  %xmm11, %xmm1
        subsd   %xmm10, %xmm1
        divsd   %xmm1, %xmm0
        movapd  %xmm0, %xmm12                   /* contact */
        movapd  %xmm12, %xmm13
        subsd   8(%r13), %xmm13
        mulsd   %xmm10, %xmm13
        addsd   32(%r13), %xmm13                /* pstar */
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm12
        jb      .Lcontneg

        /* star(L, ul, sl, contact, pstar, us) */
        movapd  %xmm8, %xmm0
        subsd   8(%r13), %xmm0                  /* numer */
        movapd  %xmm8, %xmm1
        subsd   %xmm12, %xmm1                   /* denom */
        movsd   (%r13), %xmm2
        mulsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, US+0(%rbp)
        mulsd   %xmm12, %xmm2
        movsd   %xmm2, US+8(%rbp)
        movsd   UL+16(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        movsd   %xmm3, US+16(%rbp)
        movsd   UL+24(%rbp), %xmm4
        mulsd   %xmm0, %xmm4
        divsd   %xmm1, %xmm4
        movsd   %xmm4, US+24(%rbp)
        movsd   UL+32(%rbp), %xmm5
        mulsd   %xmm0, %xmm5
        movapd  %xmm13, %xmm6
        mulsd   %xmm12, %xmm6
        addsd   %xmm6, %xmm5
        movsd   32(%r13), %xmm6
        mulsd   8(%r13), %xmm6
        subsd   %xmm6, %xmm5
        divsd   %xmm1, %xmm5
        movsd   %xmm5, US+32(%rbp)
        xorl    %r11d, %r11d
.LfluxL:
        movsd   US(%rbp,%r11), %xmm0
        subsd   UL(%rbp,%r11), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   FL(%rbp,%r11), %xmm0
        movsd   %xmm0, (%r15,%r11)
        addq    $8, %r11
        cmpq    $40, %r11
        jne     .LfluxL
        jmp     .Lafterriemann

.Lcontneg:
        /* star(R, ur, sr, contact, pstar, us) */
        movapd  %xmm9, %xmm0
        subsd   8(%r14), %xmm0                  /* numer */
        movapd  %xmm9, %xmm1
        subsd   %xmm12, %xmm1                   /* denom */
        movsd   (%r14), %xmm2
        mulsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, US+0(%rbp)
        mulsd   %xmm12, %xmm2
        movsd   %xmm2, US+8(%rbp)
        movsd   UR+16(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        movsd   %xmm3, US+16(%rbp)
        movsd   UR+24(%rbp), %xmm4
        mulsd   %xmm0, %xmm4
        divsd   %xmm1, %xmm4
        movsd   %xmm4, US+24(%rbp)
        movsd   UR+32(%rbp), %xmm5
        mulsd   %xmm0, %xmm5
        movapd  %xmm13, %xmm6
        mulsd   %xmm12, %xmm6
        addsd   %xmm6, %xmm5
        movsd   32(%r14), %xmm6
        mulsd   8(%r14), %xmm6
        subsd   %xmm6, %xmm5
        divsd   %xmm1, %xmm5
        movsd   %xmm5, US+32(%rbp)
        xorl    %r11d, %r11d
.LfluxR:
        movsd   US(%rbp,%r11), %xmm0
        subsd   UR(%rbp,%r11), %xmm0
        mulsd   %xmm9, %xmm0
        addsd   FR(%rbp,%r11), %xmm0
        movsd   %xmm0, (%r15,%r11)
        addq    $8, %r11
        cmpq    $40, %r11
        jne     .LfluxR
        jmp     .Lafterriemann

.Lcopyfl:
        xorl    %r11d, %r11d
.Lcfl:
        movsd   FL(%rbp,%r11), %xmm0
        movsd   %xmm0, (%r15,%r11)
        addq    $8, %r11
        cmpq    $40, %r11
        jne     .Lcfl
        jmp     .Lafterriemann

.Lcopyfr:
        xorl    %r11d, %r11d
.Lcfr:
        movsd   FR(%rbp,%r11), %xmm0
        movsd   %xmm0, (%r15,%r11)
        addq    $8, %r11
        cmpq    $40, %r11
        jne     .Lcfr

.Lafterriemann:
        /* ---- artificial viscosity ---- */
        movsd   SVCVISC(%rbp), %xmm7
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm7
        je      .Lnoflux
        movsd   -48(%r9), %xmm0                 /* a[VELX] */
        subsd   8(%r9), %xmm0                   /* d */
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   %xmm7, %xmm0                    /* nu */
        movapd  %xmm0, %xmm8
        leaq    -56(%r9), %rax
        CONSM   %rax, UL
        CONSM   %r9, UR
        xorl    %r11d, %r11d
.Lvisc:
        movsd   UL(%rbp,%r11), %xmm0
        subsd   UR(%rbp,%r11), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   (%r15,%r11), %xmm0
        movsd   %xmm0, (%r15,%r11)
        addq    $8, %r11
        cmpq    $40, %r11
        jne     .Lvisc

.Lnoflux:
        /* prevp <- qp */
        movupd  QP+0(%rbp), %xmm0
        movupd  %xmm0, PREVP+0(%rbp)
        movupd  QP+16(%rbp), %xmm0
        movupd  %xmm0, PREVP+16(%rbp)
        movupd  QP+32(%rbp), %xmm0
        movupd  %xmm0, PREVP+32(%rbp)
        movsd   QP+48(%rbp), %xmm0
        movsd   %xmm0, PREVP+48(%rbp)

        addq    $56, %r9
        incq    %rbx
        cmpq    %rdi, %rbx
        jle     .Lcell

        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

/* ======================================================================= */
        .section .rodata
        .align  16
.LCabs:         .quad   0x7fffffffffffffff
                .quad   0x7fffffffffffffff
        .align  8
.LCone:         .quad   0x3ff0000000000000      /* 1.0      */
.LChalf:        .quad   0x3fe0000000000000      /* 0.5      */
.LCquarter:     .quad   0x3fd0000000000000      /* 0.25     */
.LCthree:       .quad   0x4008000000000000      /* 3.0      */
.LCfour:        .quad   0x4010000000000000      /* 4.0      */
.LCfive:        .quad   0x4014000000000000      /* 5.0      */
.LCsix:         .quad   0x4018000000000000      /* 6.0      */
.LCseven:       .quad   0x401c000000000000      /* 7.0      */
.LCeleven:      .quad   0x4026000000000000      /* 11.0     */
.LC13_12:       .quad   0x3ff1555555555555      /* 13.0/12  */
.LC01:          .quad   0x3fb999999999999a      /* 0.1      */
.LC03:          .quad   0x3fd3333333333333      /* 0.3      */
.LC06:          .quad   0x3fe3333333333333      /* 0.6      */
.LC075:         .quad   0x3fe8000000000000      /* 0.75     */
.LC085:         .quad   0x3feb333333333333      /* 0.85     */
.LC1em36:       .quad   0x38754484932d2e72      /* 1e-36    */
.LC1em99:       .quad   0x2b617f7d4ed8c33e      /* 1e-99    */
        .section .note.GNU-stack,"",@progbits
