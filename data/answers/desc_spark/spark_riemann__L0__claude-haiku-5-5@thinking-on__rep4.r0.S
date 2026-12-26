/* spark_riemann: x86-64 GNU as, AT&T syntax, System V ABI.
 * Scalar SSE2 translation of the HLLC-style face flux routine.
 *
 * Arguments:
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 */

    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $280, %rsp

    movq %rdi, %r12                 /* n */
    movq %rsi, %r13                 /* qm */
    movq %rdx, %r14                 /* qp */
    movq %rcx, %r15                 /* shock */
    movq %r8, %rbx                  /* hybrid */
    movq %r9, %rbp                  /* flux */
    movsd %xmm0, 0(%rsp)            /* tiny */
    xorl %r11d, %r11d               /* f = 0 */

/* Stack layout:
 *   0      tiny
 *   8..47  UL[0..4]
 *   48..87 UR[0..4]
 *   88..127 FL[0..4]
 *   128..167 FR[0..4]
 *   168..207 US[0..4]
 *   208    L pointer (unused copy)
 *   216    R pointer (unused copy)
 *   224    F pointer
 *   232    SL
 *   240    SR
 *   248    qs
 *   256    ps
 */

.Lloop:
    cmpq %r12, %r11
    jg .Lexit

    movq %r11, %rax
    imulq $56, %rax, %rax
    leaq (%r14,%rax), %rsi          /* L = qp + 7*f */
    leaq 56(%r13,%rax), %rdi        /* R = qm + 7*(f+1) */
    leaq (%r11,%r11,4), %rax        /* 5*f */
    leaq (%rbp,%rax,8), %rax        /* F = flux + 5*f */
    movq %rax, 224(%rsp)

    movsd 0(%rsi), %xmm1           /* rL */
    movsd 8(%rsi), %xmm2           /* uL */
    movsd 32(%rsi), %xmm3          /* pL */
    movsd 0(%rdi), %xmm4           /* rR */
    movsd 8(%rdi), %xmm5           /* uR */
    movsd 32(%rdi), %xmm6          /* pR */
    movsd 0(%rsp), %xmm0           /* tiny */
    pxor %xmm7, %xmm7              /* 0.0 */

    /* if ((rL<tiny && rL>0) || (rR<tiny && rR>0) ||
           (pL<tiny && pL>0) || (pR<tiny && pR>0)) -> F = 0 */
    comisd %xmm1, %xmm0            /* tiny vs rL */
    jbe .Lc2
    comisd %xmm7, %xmm1            /* rL vs 0 */
    ja .Ltiny
.Lc2:
    comisd %xmm4, %xmm0
    jbe .Lc3
    comisd %xmm7, %xmm4
    ja .Ltiny
.Lc3:
    comisd %xmm3, %xmm0
    jbe .Lc4
    comisd %xmm7, %xmm3
    ja .Ltiny
.Lc4:
    comisd %xmm6, %xmm0
    jbe .Lc5
    comisd %xmm7, %xmm6
    ja .Ltiny
.Lc5:

    /* cL = sqrt(gL*pL/rL), cR = sqrt(gR*pR/rR) */
    movsd 40(%rsi), %xmm8
    mulsd %xmm3, %xmm8
    divsd %xmm1, %xmm8
    sqrtsd %xmm8, %xmm8             /* cL */
    movsd 40(%rdi), %xmm9
    mulsd %xmm6, %xmm9
    divsd %xmm4, %xmm9
    sqrtsd %xmm9, %xmm9             /* cR */

    /* SL = min(uL-cL, uR-cR) with C tie/NaN semantics */
    movapd %xmm2, %xmm10
    subsd %xmm8, %xmm10             /* uL - cL */
    movapd %xmm5, %xmm11
    subsd %xmm9, %xmm11             /* uR - cR */
    minsd %xmm11, %xmm10            /* SL = (aL<aR) ? aL : aR */

    /* SR = max(uL+cL, uR+cR) */
    movapd %xmm2, %xmm12
    addsd %xmm8, %xmm12             /* uL + cL */
    movapd %xmm5, %xmm13
    addsd %xmm9, %xmm13             /* uR + cR */
    maxsd %xmm13, %xmm12            /* SR = (bL>bR) ? bL : bR */

    movsd %xmm10, 232(%rsp)         /* SL */
    movsd %xmm12, 240(%rsp)         /* SR */

    /* ---- Left state: u2L, UL, FL ---- */
    movsd 16(%rsi), %xmm10          /* vL */
    movsd 24(%rsi), %xmm11          /* wL */
    movapd %xmm2, %xmm12
    mulsd %xmm2, %xmm12             /* uL*uL */
    movapd %xmm10, %xmm13
    mulsd %xmm10, %xmm13            /* vL*vL */
    addsd %xmm13, %xmm12
    movapd %xmm11, %xmm13
    mulsd %xmm11, %xmm13            /* wL*wL */
    addsd %xmm13, %xmm12            /* u2L */

    movsd %xmm1, 8(%rsp)            /* UL[0] = rL */
    movapd %xmm1, %xmm13
    mulsd %xmm2, %xmm13
    movsd %xmm13, 16(%rsp)          /* UL[1] = rL*uL */
    movapd %xmm1, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm13, 24(%rsp)          /* UL[2] = rL*vL */
    movapd %xmm1, %xmm13
    mulsd %xmm11, %xmm13
    movsd %xmm13, 32(%rsp)          /* UL[3] = rL*wL */
    movabs $0x3FE0000000000000, %rax   /* 0.5 */
    movq %rax, %xmm14
    movapd %xmm1, %xmm13
    mulsd %xmm14, %xmm13            /* 0.5*rL */
    mulsd %xmm12, %xmm13            /* *u2L */
    addsd 48(%rsi), %xmm13          /* + RHOE */
    movsd %xmm13, 40(%rsp)          /* UL[4] */

    movsd 16(%rsp), %xmm13          /* FL[0] = rL*uL */
    movsd %xmm13, 88(%rsp)
    movapd %xmm13, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm3, %xmm12
    movsd %xmm12, 96(%rsp)          /* FL[1] */
    movapd %xmm13, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 104(%rsp)         /* FL[2] */
    movapd %xmm13, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 112(%rsp)         /* FL[3] */
    movsd 40(%rsp), %xmm12
    addsd %xmm3, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 120(%rsp)         /* FL[4] */

    /* ---- Right state: u2R, UR, FR ---- */
    movsd 16(%rdi), %xmm10          /* vR */
    movsd 24(%rdi), %xmm11          /* wR */
    movapd %xmm5, %xmm12
    mulsd %xmm5, %xmm12
    movapd %xmm10, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    movapd %xmm11, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12            /* u2R */

    movsd %xmm4, 48(%rsp)           /* UR[0] = rR */
    movapd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm13, 56(%rsp)          /* UR[1] */
    movapd %xmm4, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm13, 64(%rsp)          /* UR[2] */
    movapd %xmm4, %xmm13
    mulsd %xmm11, %xmm13
    movsd %xmm13, 72(%rsp)          /* UR[3] */
    movabs $0x3FE0000000000000, %rax   /* 0.5 */
    movq %rax, %xmm14
    movapd %xmm4, %xmm13
    mulsd %xmm14, %xmm13
    mulsd %xmm12, %xmm13
    addsd 48(%rdi), %xmm13
    movsd %xmm13, 80(%rsp)          /* UR[4] */

    movsd 56(%rsp), %xmm13          /* FR[0] = rR*uR */
    movsd %xmm13, 128(%rsp)
    movapd %xmm13, %xmm12
    mulsd %xmm5, %xmm12
    addsd %xmm6, %xmm12
    movsd %xmm12, 136(%rsp)         /* FR[1] */
    movapd %xmm13, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 144(%rsp)         /* FR[2] */
    movapd %xmm13, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 152(%rsp)         /* FR[3] */
    movsd 80(%rsp), %xmm12
    addsd %xmm6, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm12, 160(%rsp)         /* FR[4] */

    /* ---- Hybrid shock-capturing branch ---- */
    testq %rbx, %rbx
    jz .Lnohyb
    movq (%r15,%r11,8), %rax        /* shock[f] */
    testq %rax, %rax
    jnz .Lhyb
    movq 8(%r15,%r11,8), %rax       /* shock[f+1] */
    testq %rax, %rax
    jz .Lnohyb
.Lhyb:
    movsd 232(%rsp), %xmm10         /* SL */
    movsd 240(%rsp), %xmm12         /* SR */
    comisd %xmm7, %xmm10           /* SL > 0 ? */
    ja .Lhcopyl
    comisd %xmm12, %xmm7           /* SR < 0 ? */
    ja .Lhcopyr

    movapd %xmm12, %xmm13
    subsd %xmm10, %xmm13            /* SR - SL */
    movapd %xmm12, %xmm9
    mulsd %xmm10, %xmm9             /* SR*SL */
    movq 224(%rsp), %rdx
    xorl %r10d, %r10d
.Lhloop:
    movsd 88(%rsp,%r10,8), %xmm14   /* FL[v] */
    mulsd %xmm12, %xmm14            /* SR*FL */
    movsd 128(%rsp,%r10,8), %xmm15  /* FR[v] */
    mulsd %xmm10, %xmm15            /* SL*FR */
    subsd %xmm15, %xmm14            /* SR*FL - SL*FR */
    movsd 48(%rsp,%r10,8), %xmm15   /* UR[v] */
    subsd 8(%rsp,%r10,8), %xmm15    /* UR[v] - UL[v] */
    mulsd %xmm9, %xmm15             /* (SR*SL)*(UR-UL) */
    addsd %xmm15, %xmm14
    divsd %xmm13, %xmm14            /* / (SR-SL) */
    movsd %xmm14, (%rdx,%r10,8)
    incq %r10
    cmpq $5, %r10
    jl .Lhloop
    jmp .Lnext

.Lhcopyl:
    leaq 88(%rsp), %rax
    movq 224(%rsp), %rdx
    jmp .Lcopy
.Lhcopyr:
    leaq 128(%rsp), %rax
    movq 224(%rsp), %rdx
    jmp .Lcopy

    /* ---- Non-hybrid HLLC ---- */
.Lnohyb:
    movsd 232(%rsp), %xmm10         /* SL */
    comisd %xmm7, %xmm10
    jb .Lnh_cont                    /* SL < 0 (or NaN) */
    leaq 88(%rsp), %rax             /* F = FL */
    movq 224(%rsp), %rdx
    jmp .Lcopy
.Lnh_cont:
    movsd 240(%rsp), %xmm12         /* SR */

    /* nR = SR-uR, nL = SL-uL */
    movapd %xmm12, %xmm8
    subsd %xmm5, %xmm8              /* nR */
    movapd %xmm10, %xmm9
    subsd %xmm2, %xmm9              /* nL */

    /* num = rR*uR*nR - rL*uL*nL + pL - pR */
    movapd %xmm4, %xmm11
    mulsd %xmm5, %xmm11             /* rR*uR */
    mulsd %xmm8, %xmm11             /* A */
    movapd %xmm1, %xmm13
    mulsd %xmm2, %xmm13             /* rL*uL */
    mulsd %xmm9, %xmm13             /* B */
    subsd %xmm13, %xmm11            /* A - B */
    addsd %xmm3, %xmm11             /* + pL */
    subsd %xmm6, %xmm11             /* - pR */

    /* den = rR*nR - rL*nL */
    movapd %xmm4, %xmm13
    mulsd %xmm8, %xmm13             /* C */
    movapd %xmm1, %xmm15
    mulsd %xmm9, %xmm15             /* D */
    subsd %xmm15, %xmm13            /* den */

    divsd %xmm13, %xmm11            /* qs */
    movsd %xmm11, 248(%rsp)         /* qs */

    /* ps = rL*nL*(qs-uL) + pL */
    movapd %xmm1, %xmm14
    mulsd %xmm9, %xmm14             /* rL*nL */
    movapd %xmm11, %xmm15
    subsd %xmm2, %xmm15             /* qs - uL */
    mulsd %xmm15, %xmm14
    addsd %xmm3, %xmm14             /* ps */
    movsd %xmm14, 256(%rsp)

    comisd %xmm7, %xmm11           /* qs >= 0 ? */
    jae .Lcaseq_L
    comisd %xmm7, %xmm12           /* SR >= 0 ? */
    jae .Lcase_R
    leaq 128(%rsp), %rax            /* F = FR */
    movq 224(%rsp), %rdx
    jmp .Lcopy

.Lcaseq_L:
    movapd %xmm10, %xmm13
    subsd %xmm11, %xmm13            /* dL = SL - qs */

    movsd 8(%rsp), %xmm15          /* UL[0] */
    mulsd %xmm9, %xmm15
    divsd %xmm13, %xmm15
    movsd %xmm15, 168(%rsp)         /* US[0] */
    movapd %xmm15, %xmm14
    mulsd 248(%rsp), %xmm14
    movsd %xmm14, 176(%rsp)         /* US[1] = US[0]*qs */

    movsd 24(%rsp), %xmm14          /* UL[2] */
    mulsd %xmm9, %xmm14
    divsd %xmm13, %xmm14
    movsd %xmm14, 184(%rsp)         /* US[2] */

    movsd 32(%rsp), %xmm14          /* UL[3] */
    mulsd %xmm9, %xmm14
    divsd %xmm13, %xmm14
    movsd %xmm14, 192(%rsp)         /* US[3] */

    movsd 40(%rsp), %xmm14          /* UL[4] */
    mulsd %xmm9, %xmm14
    divsd %xmm13, %xmm14            /* UL4*nL/dL */
    movsd 256(%rsp), %xmm15         /* ps */
    mulsd 248(%rsp), %xmm15         /* ps*qs */
    movapd %xmm3, %xmm12
    mulsd %xmm2, %xmm12             /* pL*uL */
    subsd %xmm12, %xmm15
    divsd %xmm13, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, 200(%rsp)         /* US[4] */

    leaq 8(%rsp), %rax              /* U = UL */
    leaq 88(%rsp), %rcx             /* FF = FL */
    jmp .Lfinal

.Lcase_R:
    movapd %xmm12, %xmm13
    subsd %xmm11, %xmm13            /* dR = SR - qs */

    movsd 48(%rsp), %xmm15          /* UR[0] */
    mulsd %xmm8, %xmm15
    divsd %xmm13, %xmm15
    movsd %xmm15, 168(%rsp)         /* US[0] */
    movapd %xmm15, %xmm14
    mulsd 248(%rsp), %xmm14
    movsd %xmm14, 176(%rsp)         /* US[1] */

    movsd 64(%rsp), %xmm14          /* UR[2] */
    mulsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    movsd %xmm14, 184(%rsp)         /* US[2] */

    movsd 72(%rsp), %xmm14          /* UR[3] */
    mulsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    movsd %xmm14, 192(%rsp)         /* US[3] */

    movsd 80(%rsp), %xmm14          /* UR[4] */
    mulsd %xmm8, %xmm14
    divsd %xmm13, %xmm14            /* UR4*nR/dR */
    movsd 256(%rsp), %xmm15         /* ps */
    mulsd 248(%rsp), %xmm15         /* ps*qs */
    movapd %xmm6, %xmm9
    mulsd %xmm5, %xmm9              /* pR*uR */
    subsd %xmm9, %xmm15
    divsd %xmm13, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, 200(%rsp)         /* US[4] */

    movapd %xmm12, %xmm10           /* S = SR */
    leaq 48(%rsp), %rax             /* U = UR */
    leaq 128(%rsp), %rcx            /* FF = FR */
    jmp .Lfinal

.Lfinal:
    /* F[v] = FF[v] + S*(US[v] - U[v]) */
    movq 224(%rsp), %rdx
    xorl %r10d, %r10d
.Lfinloop:
    movsd 168(%rsp,%r10,8), %xmm14  /* US[v] */
    subsd (%rax,%r10,8), %xmm14     /* - U[v] */
    mulsd %xmm10, %xmm14            /* * S */
    addsd (%rcx,%r10,8), %xmm14     /* + FF[v] */
    movsd %xmm14, (%rdx,%r10,8)
    incq %r10
    cmpq $5, %r10
    jl .Lfinloop
    jmp .Lnext

/* Copy 5 doubles from stack at (%rax) to flux at (%rdx) */
.Lcopy:
    xorl %r10d, %r10d
.Lcopyloop:
    movq (%rax,%r10,8), %rcx
    movq %rcx, (%rdx,%r10,8)
    incq %r10
    cmpq $5, %r10
    jl .Lcopyloop
    jmp .Lnext

/* Zero flux for this face */
.Ltiny:
    movq 224(%rsp), %rdx
    movups %xmm7, 0(%rdx)
    movups %xmm7, 16(%rdx)
    movq %xmm7, 32(%rdx)
    jmp .Lnext

.Lnext:
    incq %r11
    jmp .Lloop

.Lexit:
    addq $280, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
