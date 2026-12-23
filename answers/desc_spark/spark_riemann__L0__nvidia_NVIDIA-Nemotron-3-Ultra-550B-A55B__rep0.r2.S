.section .rodata
.align 16
const_zero:
    .quad 0, 0
const_half:
    .quad 0x3fe0000000000000, 0x3fe0000000000000   /* 0.5 */
const_one:
    .quad 0x3ff0000000000000, 0x3ff0000000000000   /* 1.0 */

.section .text
.align 16
.globl spark_riemann
.type spark_riemann, @function
spark_riemann:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load 7th argument (flux) before stack allocation */
    movq    56(%rsp), %rbp        /* flux = 7th arg (after 6 pushes) */

    /* Stack frame for local arrays (UL, UR, FL, FR, US) and saved scalars */
    subq    $264, %rsp            /* 264 bytes (16-byte aligned) */

    /* Argument registers:
       rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny */
    movq    %rdi, %r12            /* r12 = n */
    movq    %rsi, %r13            /* r13 = qm */
    movq    %rdx, %r14            /* r14 = qp */
    movq    %rcx, %r15            /* r15 = shock */
    movq    %r8,  %rbx            /* rbx = hybrid */
    movsd   %xmm0, 248(%rsp)      /* save tiny to stack */
    movq    %rbp, %r8             /* r8 = flux (F_ptr) */

    /* Initialize pointers for f=0 */
    movq    %r14, %r11            /* L_ptr = qp */
    movq    %r13, %r9             /* R_ptr = qm */
    addq    $56, %r9              /* R_ptr += 56 (cell 0 right face) */
    movq    %r15, %rsi            /* shock_f_ptr = shock */
    movq    %r15, %rdi
    addq    $8, %rdi              /* shock_f1_ptr = shock+8 */

    xorq    %r10, %r10            /* f = 0 */
    xorpd   %xmm0, %xmm0          /* xmm0 = 0.0 */

.loop:
    /* Reload tiny threshold */
    movsd   248(%rsp), %xmm1      /* xmm1 = tiny */

    /* Load left state (L = qp + 7*f) */
    movsd   (%r11),           %xmm2    /* rL */
    movsd   8(%r11),          %xmm3    /* uL */
    movsd   16(%r11),         %xmm4    /* vL */
    movsd   24(%r11),         %xmm5    /* wL */
    movsd   40(%r11),         %xmm6    /* pL */
    movsd   48(%r11),         %xmm7    /* gammaL */
    movsd   56(%r11),         %xmm8    /* rhoeL */

    /* Load right state (R = qm + 7*(f+1)) */
    movsd   (%r9),            %xmm9    /* rR */
    movsd   8(%r9),           %xmm10   /* uR */
    movsd   16(%r9),          %xmm11   /* vR */
    movsd   24(%r9),          %xmm12   /* wR */
    movsd   40(%r9),          %xmm13   /* pR */
    movsd   48(%r9),          %xmm14   /* gammaR */
    movsd   56(%r9),          %xmm15   /* rhoeR */

    /* Save scalars needed later for qs calculation */
    movsd   %xmm2, 200(%rsp)   /* rL_stack */
    movsd   %xmm3, 208(%rsp)   /* uL_stack */
    movsd   %xmm6, 216(%rsp)   /* pL_stack */
    movsd   %xmm9, 224(%rsp)   /* rR_stack */
    movsd   %xmm10, 232(%rsp)  /* uR_stack */
    movsd   %xmm13, 240(%rsp)  /* pR_stack */

    /* Load shock values */
    movq    (%rsi), %rax       /* shock[f] */
    movq    (%rdi), %rcx       /* shock[f+1] */

    /* Tiny check */
    ucomisd %xmm1, %xmm2       /* rL < tiny? */
    jb      .check_rL_pos
    jmp     .check_rR
.check_rL_pos:
    ucomisd %xmm0, %xmm2       /* rL > 0? */
    ja      .tiny_zero_flux
.check_rR:
    ucomisd %xmm1, %xmm9       /* rR < tiny? */
    jb      .check_rR_pos
    jmp     .check_pL
.check_rR_pos:
    ucomisd %xmm0, %xmm9       /* rR > 0? */
    ja      .tiny_zero_flux
.check_pL:
    ucomisd %xmm1, %xmm6       /* pL < tiny? */
    jb      .check_pL_pos
    jmp     .check_pR
.check_pL_pos:
    ucomisd %xmm0, %xmm6       /* pL > 0? */
    ja      .tiny_zero_flux
.check_pR:
    ucomisd %xmm1, %xmm13      /* pR < tiny? */
    jb      .check_pR_pos
    jmp     .after_tiny_check
.check_pR_pos:
    ucomisd %xmm0, %xmm13      /* pR > 0? */
    ja      .tiny_zero_flux
.after_tiny_check:

    /* cL = sqrt(gammaL * pL / rL) */
    movsd   %xmm7, %xmm1
    mulsd   %xmm6, %xmm1
    divsd   %xmm2, %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, %xmm7       /* xmm7 = cL (overwrite gammaL) */

    /* cR = sqrt(gammaR * pR / rR) */
    movsd   %xmm14, %xmm1
    mulsd   %xmm13, %xmm1
    divsd   %xmm9, %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, %xmm14      /* xmm14 = cR (overwrite gammaR) */

    /* SL = min(uL - cL, uR - cR) */
    movsd   %xmm3, %xmm1
    subsd   %xmm7, %xmm1       /* uL - cL */
    movsd   %xmm10, %xmm2
    subsd   %xmm14, %xmm2      /* uR - cR */
    ucomisd %xmm2, %xmm1
    jb      .SL_is_xmm1
    movsd   %xmm2, %xmm1
.SL_is_xmm1:
    /* xmm1 = SL */

    /* SR = max(uL + cL, uR + cR) */
    movsd   %xmm3, %xmm2
    addsd   %xmm7, %xmm2       /* uL + cL */
    movsd   %xmm10, %xmm7
    addsd   %xmm14, %xmm7      /* uR + cR */
    ucomisd %xmm7, %xmm2
    ja      .SR_is_xmm2
    movsd   %xmm7, %xmm2
.SR_is_xmm2:
    /* xmm2 = SR */

    /* u2L = uL^2 + vL^2 + wL^2 */
    movsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   %xmm4, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm7
    movsd   %xmm5, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm7       /* xmm7 = u2L */

    /* UL array */
    movsd   %xmm2, 0(%rsp)           /* UL[0] = rL */
    movsd   %xmm2, %xmm1
    mulsd   %xmm3, %xmm1
    movsd   %xmm1, 8(%rsp)           /* UL[1] = rL*uL */
    movsd   %xmm2, %xmm1
    mulsd   %xmm4, %xmm1
    movsd   %xmm1, 16(%rsp)          /* UL[2] = rL*vL */
    movsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, 24(%rsp)          /* UL[3] = rL*wL */
    movsd   %xmm2, %xmm1
    mulsd   %xmm7, %xmm1
    mulsd   const_half(%rip), %xmm1
    addsd   %xmm8, %xmm1
    movsd   %xmm1, 32(%rsp)          /* UL[4] = 0.5*rL*u2L + rhoeL */

    /* FL array */
    movsd   %xmm2, %xmm1
    mulsd   %xmm3, %xmm1
    movsd   %xmm1, 80(%rsp)          /* FL[0] = rL*uL */
    mulsd   %xmm3, %xmm1
    addsd   %xmm6, %xmm1
    movsd   %xmm1, 88(%rsp)          /* FL[1] = FL[0]*uL + pL */
    movsd   80(%rsp), %xmm1
    mulsd   %xmm4, %xmm1
    movsd   %xmm1, 96(%rsp)          /* FL[2] = FL[0]*vL */
    movsd   80(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, 104(%rsp)         /* FL[3] = FL[0]*wL */
    movsd   32(%rsp), %xmm1          /* UL[4] */
    addsd   %xmm6, %xmm1
    mulsd   %xmm3, %xmm1
    movsd   %xmm1, 112(%rsp)         /* FL[4] = (UL[4]+pL)*uL */

    /* u2R = uR^2 + vR^2 + wR^2 */
    movsd   %xmm10, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   %xmm11, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm14
    movsd   %xmm12, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm14           /* xmm14 = u2R */

    /* UR array */
    movsd   %xmm9, 40(%rsp)          /* UR[0] = rR */
    movsd   %xmm9, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 48(%rsp)          /* UR[1] = rR*uR */
    movsd   %xmm9, %xmm1
    mulsd   %xmm11, %xmm1
    movsd   %xmm1, 56(%rsp)          /* UR[2] = rR*vR */
    movsd   %xmm9, %xmm1
    mulsd   %xmm12, %xmm1
    movsd   %xmm1, 64(%rsp)          /* UR[3] = rR*wR */
    movsd   %xmm9, %xmm1
    mulsd   %xmm14, %xmm1
    mulsd   const_half(%rip), %xmm1
    addsd   %xmm15, %xmm1
    movsd   %xmm1, 72(%rsp)          /* UR[4] = 0.5*rR*u2R + rhoeR */

    /* FR array */
    movsd   %xmm9, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 120(%rsp)         /* FR[0] = rR*uR */
    mulsd   %xmm10, %xmm1
    addsd   %xmm13, %xmm1
    movsd   %xmm1, 128(%rsp)         /* FR[1] = FR[0]*uR + pR */
    movsd   120(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    movsd   %xmm1, 136(%rsp)         /* FR[2] = FR[0]*vR */
    movsd   120(%rsp), %xmm1
    mulsd   %xmm12, %xmm1
    movsd   %xmm1, 144(%rsp)         /* FR[3] = FR[0]*wR */
    movsd   72(%rsp), %xmm1          /* UR[4] */
    addsd   %xmm13, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 152(%rsp)         /* FR[4] = (UR[4]+pR)*uR */

    /* Hybrid and shock check */
    testq   %rbx, %rbx
    jz      .no_hybrid
    testq   %rax, %rax
    jnz     .hybrid_shock
    testq   %rcx, %rcx
    jnz     .hybrid_shock
.no_hybrid:
    ucomisd %xmm0, %xmm1       /* SL >= 0? */
    jae     .SL_ge_0

    /* Compute qs (complex branch) */
    /* Load saved scalars */
    movsd   200(%rsp), %xmm3   /* rL */
    movsd   208(%rsp), %xmm4   /* uL */
    movsd   216(%rsp), %xmm5   /* pL */
    movsd   224(%rsp), %xmm6   /* rR */
    movsd   232(%rsp), %xmm7   /* uR */
    movsd   240(%rsp), %xmm8   /* pR */

    /* nL = SL - uL */
    movsd   %xmm1, %xmm9
    subsd   %xmm4, %xmm9       /* nL */
    /* nR = SR - uR */
    movsd   %xmm2, %xmm10
    subsd   %xmm7, %xmm10      /* nR */

    /* numerator = rR*uR*nR - rL*uL*nL + pL - pR */
    movsd   %xmm6, %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm10, %xmm11     /* rR*uR*nR */
    movsd   %xmm3, %xmm12
    mulsd   %xmm4, %xmm12
    mulsd   %xmm9, %xmm12      /* rL*uL*nL */
    subsd   %xmm12, %xmm11
    addsd   %xmm5, %xmm11
    subsd   %xmm8, %xmm11

    /* denominator = rR*nR - rL*nL */
    movsd   %xmm6, %xmm12
    mulsd   %xmm10, %xmm12
    movsd   %xmm3, %xmm13
    mulsd   %xmm9, %xmm13
    subsd   %xmm13, %xmm12

    divsd   %xmm12, %xmm11     /* qs in xmm11 */

    ucomisd %xmm0, %xmm11      /* qs >= 0? */
    jae     .qs_ge_0

    ucomisd %xmm0, %xmm2       /* SR >= 0? */
    jae     .SR_ge_0

    /* else F = FR */
    jmp     .use_FR

.qs_ge_0:
    /* S = SL, U = UL, FF = FL */
    /* dL = SL - qs */
    movsd   %xmm1, %xmm12
    subsd   %xmm11, %xmm12     /* dL */
    /* US[0] = UL[0] * nL / dL */
    movsd   0(%rsp), %xmm13
    mulsd   %xmm9, %xmm13
    divsd   %xmm12, %xmm13
    movsd   %xmm13, 160(%rsp)
    /* US[1] = US[0] * qs */
    mulsd   %xmm11, %xmm13
    movsd   %xmm13, 168(%rsp)
    /* US[2] = UL[2] * nL / dL */
    movsd   16(%rsp), %xmm13
    mulsd   %xmm9, %xmm13
    divsd   %xmm12, %xmm13
    movsd   %xmm13, 176(%rsp)
    /* US[3] = UL[3] * nL / dL */
    movsd   24(%rsp), %xmm13
    mulsd   %xmm9, %xmm13
    divsd   %xmm12, %xmm13
    movsd   %xmm13, 184(%rsp)
    /* US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL */
    /* ps = rL * nL * (qs - uL) + pL */
    movsd   %xmm3, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm11, %xmm14
    subsd   %xmm4, %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm5, %xmm13      /* ps */
    /* (ps*qs - pL*uL)/dL */
    movsd   %xmm13, %xmm14
    mulsd   %xmm11, %xmm14
    movsd   %xmm5, %xmm15
    mulsd   %xmm4, %xmm15
    subsd   %xmm15, %xmm14
    divsd   %xmm12, %xmm14
    /* UL[4]*nL/dL */
    movsd   32(%rsp), %xmm15
    mulsd   %xmm9, %xmm15
    divsd   %xmm12, %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, 192(%rsp)

    /* F = FL + SL*(US - UL) */
    movsd   %xmm1, %xmm3       /* S = SL */
    /* v=0 */
    movsd   80(%rsp), %xmm4
    movsd   160(%rsp), %xmm5
    movsd   0(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r8)
    /* v=1 */
    movsd   88(%rsp), %xmm4
    movsd   168(%rsp), %xmm5
    movsd   8(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 8(%r8)
    /* v=2 */
    movsd   96(%rsp), %xmm4
    movsd   176(%rsp), %xmm5
    movsd   16(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 16(%r8)
    /* v=3 */
    movsd   104(%rsp), %xmm4
    movsd   184(%rsp), %xmm5
    movsd   24(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 24(%r8)
    /* v=4 */
    movsd   112(%rsp), %xmm4
    movsd   192(%rsp), %xmm5
    movsd   32(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 32(%r8)
    jmp     .continue_loop

.SR_ge_0:
    /* S = SR, U = UR, FF = FR */
    /* dR = SR - qs */
    movsd   %xmm2, %xmm12
    subsd   %xmm11, %xmm12     /* dR */
    /* US[0] = UR[0] * nR / dR */
    movsd   40(%rsp), %xmm13
    mulsd   %xmm10, %xmm13
    divsd   %xmm12, %xmm13
    movsd   %xmm13, 160(%rsp)
    /* US[1] = US[0] * qs */
    mulsd   %xmm11, %xmm13
    movsd   %xmm13, 168(%rsp)
    /* US[2] = UR[2] * nR / dR */
    movsd   56(%rsp), %xmm13
    mulsd   %xmm10, %xmm13
    divsd   %xmm12, %xmm13
    movsd   %xmm13, 176(%rsp)
    /* US[3] = UR[3] * nR / dR */
    movsd   64(%rsp), %xmm13
    mulsd   %xmm10, %xmm13
    divsd   %xmm12, %xmm13
    movsd   %xmm13, 184(%rsp)
    /* US[4] = UR[4]*nR/dR + (ps*qs - pR*uR)/dR */
    /* recompute ps (same as before) */
    movsd   200(%rsp), %xmm3   /* rL */
    movsd   208(%rsp), %xmm4   /* uL */
    movsd   216(%rsp), %xmm5   /* pL */
    movsd   %xmm1, %xmm9
    subsd   %xmm4, %xmm9       /* nL */
    movsd   %xmm3, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm11, %xmm14
    subsd   %xmm4, %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm5, %xmm13      /* ps */
    /* (ps*qs - pR*uR)/dR */
    movsd   %xmm13, %xmm14
    mulsd   %xmm11, %xmm14
    movsd   240(%rsp), %xmm15  /* pR */
    movsd   232(%rsp), %xmm6   /* uR */
    mulsd   %xmm6, %xmm15
    subsd   %xmm15, %xmm14
    divsd   %xmm12, %xmm14
    /* UR[4]*nR/dR */
    movsd   72(%rsp), %xmm15
    mulsd   %xmm10, %xmm15
    divsd   %xmm12, %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, 192(%rsp)

    /* F = FR + SR*(US - UR) */
    movsd   %xmm2, %xmm3       /* S = SR */
    /* v=0 */
    movsd   120(%rsp), %xmm4
    movsd   160(%rsp), %xmm5
    movsd   40(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r8)
    /* v=1 */
    movsd   128(%rsp), %xmm4
    movsd   168(%rsp), %xmm5
    movsd   48(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 8(%r8)
    /* v=2 */
    movsd   136(%rsp), %xmm4
    movsd   176(%rsp), %xmm5
    movsd   56(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 16(%r8)
    /* v=3 */
    movsd   144(%rsp), %xmm4
    movsd   184(%rsp), %xmm5
    movsd   64(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 24(%r8)
    /* v=4 */
    movsd   152(%rsp), %xmm4
    movsd   192(%rsp), %xmm5
    movsd   72(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 32(%r8)
    jmp     .continue_loop

.use_FR:
    movupd  120(%rsp), %xmm5
    movupd  %xmm5, (%r8)
    movupd  136(%rsp), %xmm5
    movupd  %xmm5, 16(%r8)
    movsd   152(%rsp), %xmm5
    movsd   %xmm5, 32(%r8)
    jmp     .continue_loop

.hybrid_shock:
    /* HLL flux */
    ucomisd %xmm0, %xmm1       /* SL > 0? */
    ja      .SL_pos
    ucomisd %xmm2, %xmm0       /* SR < 0? */
    jb      .SR_neg

    /* else compute HLL flux */
    /* denom = SR - SL */
    movsd   %xmm2, %xmm3
    subsd   %xmm1, %xmm3       /* denom */
    /* SR*SL */
    movsd   %xmm2, %xmm4
    mulsd   %xmm1, %xmm4       /* SR*SL */

    /* v=0 */
    movsd   80(%rsp), %xmm5    /* FL[0] */
    movsd   120(%rsp), %xmm6   /* FR[0] */
    movsd   0(%rsp), %xmm7     /* UL[0] */
    movsd   40(%rsp), %xmm8    /* UR[0] */
    movsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9       /* SR*FL */
    movsd   %xmm6, %xmm10
    mulsd   %xmm1, %xmm10      /* SL*FR */
    subsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    subsd   %xmm7, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm3, %xmm9
    movsd   %xmm9, (%r8)
    /* v=1 */
    movsd   88(%rsp), %xmm5
    movsd   128(%rsp), %xmm6
    movsd   8(%rsp), %xmm7
    movsd   48(%rsp), %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm6, %xmm10
    mulsd   %xmm1, %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    subsd   %xmm7, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm3, %xmm9
    movsd   %xmm9, 8(%r8)
    /* v=2 */
    movsd   96(%rsp), %xmm5
    movsd   136(%rsp), %xmm6
    movsd   16(%rsp), %xmm7
    movsd   56(%rsp), %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm6, %xmm10
    mulsd   %xmm1, %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    subsd   %xmm7, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm3, %xmm9
    movsd   %xmm9, 16(%r8)
    /* v=3 */
    movsd   104(%rsp), %xmm5
    movsd   144(%rsp), %xmm6
    movsd   24(%rsp), %xmm7
    movsd   64(%rsp), %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm6, %xmm10
    mulsd   %xmm1, %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    subsd   %xmm7, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm3, %xmm9
    movsd   %xmm9, 24(%r8)
    /* v=4 */
    movsd   112(%rsp), %xmm5
    movsd   152(%rsp), %xmm6
    movsd   32(%rsp), %xmm7
    movsd   72(%rsp), %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm6, %xmm10
    mulsd   %xmm1, %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    subsd   %xmm7, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm3, %xmm9
    movsd   %xmm9, 32(%r8)
    jmp     .continue_loop

.SL_pos:
    /* F = FL */
    movupd  80(%rsp), %xmm5
    movupd  %xmm5, (%r8)
    movupd  96(%rsp), %xmm5
    movupd  %xmm5, 16(%r8)
    movsd   112(%rsp), %xmm5
    movsd   %xmm5, 32(%r8)
    jmp     .continue_loop

.SR_neg:
    /* F = FR */
    movupd  120(%rsp), %xmm5
    movupd  %xmm5, (%r8)
    movupd  136(%rsp), %xmm5
    movupd  %xmm5, 16(%r8)
    movsd   152(%rsp), %xmm5
    movsd   %xmm5, 32(%r8)
    jmp     .continue_loop

.SL_ge_0:
    /* F = FL */
    movupd  80(%rsp), %xmm5
    movupd  %xmm5, (%r8)
    movupd  96(%rsp), %xmm5
    movupd  %xmm5, 16(%r8)
    movsd   112(%rsp), %xmm5
    movsd   %xmm5, 32(%r8)
    jmp     .continue_loop

.tiny_zero_flux:
    movupd  %xmm0, (%r8)
    movupd  %xmm0, 16(%r8)
    movsd   %xmm0, 32(%r8)

.continue_loop:
    addq    $56, %r11
    addq    $56, %r9
    addq    $40, %r8
    addq    $8, %rsi
    addq    $8, %rdi
    incq    %r10
    cmpq    %r10, %r12
    jle     .loop

.endloop:
    addq    $264, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size spark_riemann, .-spark_riemann
