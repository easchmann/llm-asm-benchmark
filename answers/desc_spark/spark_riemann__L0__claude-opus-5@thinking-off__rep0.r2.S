    .section .rodata
    .align 8
.LC_half:
    .quad 0x3fe0000000000000        /* 0.5 */

    .text
    .globl spark_riemann
    .type spark_riemann, @function

/*
 * void spark_riemann(long n,            %rdi
 *                    const double *qm,  %rsi
 *                    const double *qp,  %rdx
 *                    const long *shock, %rcx
 *                    long hybrid,       %r8
 *                    double tiny,       %xmm0
 *                    double *flux)      stack
 *
 * Local frame (offsets from %rsp):
 *    0..32   UL[0..4]
 *   40..72   FL[0..4]
 *   80..112  UR[0..4]
 *  120..152  FR[0..4]
 *  160..192  US[0..4]
 *  200       saved tiny
 *  208       scratch
 */

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r15          /* flux (7th arg, first stack slot) */

    subq    $256, %rsp
    andq    $-32, %rsp              /* align local frame */

    vmovsd  %xmm0, 200(%rsp)        /* tiny */

    movq    %rdi, %r13
    addq    $1, %r13                /* iteration count = n+1 */

    movq    %rsi, %rbx              /* qm */
    movq    %rdx, %r14              /* qp */
    /* %rcx = shock, %r8 = hybrid, %r15 = flux */

    xorl    %r12d, %r12d            /* f = 0 */

.Lloop:
    cmpq    %r13, %r12
    jge     .Ldone

    movq    %r12, %rax
    imulq   $56, %rax, %rax
    leaq    (%r14,%rax), %r9        /* L = qp + 7*f */
    leaq    56(%rbx,%rax), %r10     /* R = qm + 7*(f+1) */
    movq    %r12, %rax
    imulq   $40, %rax, %rax
    leaq    (%r15,%rax), %r11       /* F = flux + 5*f */

    /* primitives */
    vmovsd  0(%r9),   %xmm1         /* rL */
    vmovsd  8(%r9),   %xmm2         /* uL */
    vmovsd  32(%r9),  %xmm3         /* pL */
    vmovsd  0(%r10),  %xmm4         /* rR */
    vmovsd  8(%r10),  %xmm5         /* uR */
    vmovsd  32(%r10), %xmm6         /* pR */

    vxorpd  %xmm14, %xmm14, %xmm14  /* 0.0 */
    vmovsd  200(%rsp), %xmm15       /* tiny */

    /* ---- guard: (x < tiny && x > 0) for rL, rR, pL, pR ---- */
    vcmpltsd %xmm15, %xmm1, %xmm7   /* rL < tiny */
    vcmpltsd %xmm1, %xmm14, %xmm8   /* 0 < rL  */
    vandpd  %xmm8, %xmm7, %xmm0

    vcmpltsd %xmm15, %xmm4, %xmm7
    vcmpltsd %xmm4, %xmm14, %xmm8
    vandpd  %xmm8, %xmm7, %xmm7
    vorpd   %xmm7, %xmm0, %xmm0

    vcmpltsd %xmm15, %xmm3, %xmm7
    vcmpltsd %xmm3, %xmm14, %xmm8
    vandpd  %xmm8, %xmm7, %xmm7
    vorpd   %xmm7, %xmm0, %xmm0

    vcmpltsd %xmm15, %xmm6, %xmm7
    vcmpltsd %xmm6, %xmm14, %xmm8
    vandpd  %xmm8, %xmm7, %xmm7
    vorpd   %xmm7, %xmm0, %xmm0

    vmovmskpd %xmm0, %eax
    testl   $1, %eax
    jz      .Lno_tiny

    vmovsd  %xmm14, 0(%r11)
    vmovsd  %xmm14, 8(%r11)
    vmovsd  %xmm14, 16(%r11)
    vmovsd  %xmm14, 24(%r11)
    vmovsd  %xmm14, 32(%r11)
    jmp     .Lnext

.Lno_tiny:
    /* cL = sqrt(gamcL*pL/rL), cR = sqrt(gamcR*pR/rR) */
    vmovsd  40(%r9), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vdivsd  %xmm1, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7     /* cL */

    vmovsd  40(%r10), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vdivsd  %xmm4, %xmm8, %xmm8
    vsqrtsd %xmm8, %xmm8, %xmm8     /* cR */

    /* SL = min(uL-cL, uR-cR) with C ternary semantics */
    vsubsd  %xmm7, %xmm2, %xmm9     /* a = uL-cL */
    vsubsd  %xmm8, %xmm5, %xmm10    /* b = uR-cR */
    vminsd  %xmm10, %xmm9, %xmm12   /* SL = a<b ? a : b */

    /* SR = max(uL+cL, uR+cR) */
    vaddsd  %xmm7, %xmm2, %xmm9     /* a = uL+cL */
    vaddsd  %xmm8, %xmm5, %xmm10    /* b = uR+cR */
    vmaxsd  %xmm10, %xmm9, %xmm13   /* SR = a>b ? a : b */

    /* ---------------- left conserved + flux ---------------- */
    vmovsd  16(%r9), %xmm9          /* vyL */
    vmovsd  24(%r9), %xmm10         /* vzL */

    vmulsd  %xmm2, %xmm2, %xmm11
    vmulsd  %xmm9, %xmm9, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11
    vmulsd  %xmm10, %xmm10, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11   /* u2L */

    vmovsd  %xmm1, 0(%rsp)          /* UL0 = rL */
    vmulsd  %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, 8(%rsp)          /* UL1 */
    vmulsd  %xmm1, %xmm9, %xmm0
    vmovsd  %xmm0, 16(%rsp)         /* UL2 */
    vmulsd  %xmm1, %xmm10, %xmm0
    vmovsd  %xmm0, 24(%rsp)         /* UL3 */
    vmovsd  .LC_half(%rip), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vaddsd  48(%r9), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)         /* UL4 */

    vmulsd  %xmm2, %xmm1, %xmm11    /* FL0 = rL*uL */
    vmovsd  %xmm11, 40(%rsp)
    vmulsd  %xmm2, %xmm11, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vmovsd  %xmm7, 48(%rsp)         /* FL1 */
    vmulsd  %xmm9, %xmm11, %xmm7
    vmovsd  %xmm7, 56(%rsp)         /* FL2 */
    vmulsd  %xmm10, %xmm11, %xmm7
    vmovsd  %xmm7, 64(%rsp)         /* FL3 */
    vaddsd  %xmm3, %xmm0, %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vmovsd  %xmm7, 72(%rsp)         /* FL4 */

    /* ---------------- right conserved + flux ---------------- */
    vmovsd  16(%r10), %xmm9         /* vyR */
    vmovsd  24(%r10), %xmm10        /* vzR */

    vmulsd  %xmm5, %xmm5, %xmm11
    vmulsd  %xmm9, %xmm9, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11
    vmulsd  %xmm10, %xmm10, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11   /* u2R */

    vmovsd  %xmm4, 80(%rsp)         /* UR0 = rR */
    vmulsd  %xmm4, %xmm5, %xmm0
    vmovsd  %xmm0, 88(%rsp)         /* UR1 */
    vmulsd  %xmm4, %xmm9, %xmm0
    vmovsd  %xmm0, 96(%rsp)         /* UR2 */
    vmulsd  %xmm4, %xmm10, %xmm0
    vmovsd  %xmm0, 104(%rsp)        /* UR3 */
    vmovsd  .LC_half(%rip), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vaddsd  48(%r10), %xmm0, %xmm0
    vmovsd  %xmm0, 112(%rsp)        /* UR4 */

    vmulsd  %xmm5, %xmm4, %xmm11    /* FR0 = rR*uR */
    vmovsd  %xmm11, 120(%rsp)
    vmulsd  %xmm5, %xmm11, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, 128(%rsp)        /* FR1 */
    vmulsd  %xmm9, %xmm11, %xmm7
    vmovsd  %xmm7, 136(%rsp)        /* FR2 */
    vmulsd  %xmm10, %xmm11, %xmm7
    vmovsd  %xmm7, 144(%rsp)        /* FR3 */
    vaddsd  %xmm6, %xmm0, %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vmovsd  %xmm7, 152(%rsp)        /* FR4 */

    /* live now: xmm1=rL xmm2=uL xmm3=pL xmm4=rR xmm5=uR xmm6=pR
       xmm12=SL xmm13=SR xmm14=0.0                                */

    /* ---------------- hybrid HLL path ---------------- */
    testq   %r8, %r8
    jz      .Lhllc
    cmpq    $0, (%rcx,%r12,8)       /* shock[f] */
    jne     .Lhll
    cmpq    $0, 8(%rcx,%r12,8)      /* shock[f+1] */
    je      .Lhllc

.Lhll:
    /* if (SL > 0.0) F = FL */
    vcmpltsd %xmm12, %xmm14, %xmm0  /* 0.0 < SL */
    vmovmskpd %xmm0, %eax
    testl   $1, %eax
    jnz     .Lcopy_FL

    /* else if (SR < 0.0) F = FR */
    vcmpltsd %xmm14, %xmm13, %xmm0  /* SR < 0.0 */
    vmovmskpd %xmm0, %eax
    testl   $1, %eax
    jnz     .Lcopy_FR

    /* else HLL average */
    vsubsd  %xmm12, %xmm13, %xmm9   /* SR - SL */
    vmulsd  %xmm12, %xmm13, %xmm10  /* SR*SL */
    xorl    %eax, %eax
.Lhll_v:
    vmovsd  40(%rsp,%rax,8), %xmm0      /* FL[v] */
    vmulsd  %xmm13, %xmm0, %xmm0        /* SR*FL[v] */
    vmovsd  120(%rsp,%rax,8), %xmm1     /* FR[v] */
    vmulsd  %xmm12, %xmm1, %xmm1        /* SL*FR[v] */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  80(%rsp,%rax,8), %xmm1      /* UR[v] */
    vmovsd  0(%rsp,%rax,8), %xmm2       /* UL[v] */
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    addq    $1, %rax
    cmpq    $5, %rax
    jl      .Lhll_v
    jmp     .Lnext

.Lcopy_FL:
    vmovsd  40(%rsp), %xmm0
    vmovsd  %xmm0, 0(%r11)
    vmovsd  48(%rsp), %xmm0
    vmovsd  %xmm0, 8(%r11)
    vmovsd  56(%rsp), %xmm0
    vmovsd  %xmm0, 16(%r11)
    vmovsd  64(%rsp), %xmm0
    vmovsd  %xmm0, 24(%r11)
    vmovsd  72(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r11)
    jmp     .Lnext

.Lcopy_FR:
    vmovsd  120(%rsp), %xmm0
    vmovsd  %xmm0, 0(%r11)
    vmovsd  128(%rsp), %xmm0
    vmovsd  %xmm0, 8(%r11)
    vmovsd  136(%rsp), %xmm0
    vmovsd  %xmm0, 16(%r11)
    vmovsd  144(%rsp), %xmm0
    vmovsd  %xmm0, 24(%r11)
    vmovsd  152(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r11)
    jmp     .Lnext

    /* ---------------- HLLC path ---------------- */
.Lhllc:
    /* if (SL >= 0.0) F = FL */
    vcmplesd %xmm12, %xmm14, %xmm0  /* 0.0 <= SL */
    vmovmskpd %xmm0, %eax
    testl   $1, %eax
    jnz     .Lcopy_FL

    /* nR = SR - uR ; nL = SL - uL */
    vsubsd  %xmm5, %xmm13, %xmm9    /* nR */
    vsubsd  %xmm2, %xmm12, %xmm10   /* nL */

    /* qs = (rR*uR*nR - rL*uL*nL + pL - pR) / (rR*nR - rL*nL) */
    vmulsd  %xmm5, %xmm4, %xmm0     /* rR*uR */
    vmulsd  %xmm9, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm1, %xmm7     /* rL*uL */
    vmulsd  %xmm10, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vsubsd  %xmm6, %xmm0, %xmm0     /* numerator */

    vmulsd  %xmm9, %xmm4, %xmm7     /* rR*nR */
    vmulsd  %xmm10, %xmm1, %xmm8    /* rL*nL */
    vsubsd  %xmm8, %xmm7, %xmm7     /* denominator */
    vdivsd  %xmm7, %xmm0, %xmm0     /* qs */

    /* ps = rL*nL*(qs - uL) + pL */
    vsubsd  %xmm2, %xmm0, %xmm11
    vmulsd  %xmm10, %xmm1, %xmm7
    vmulsd  %xmm11, %xmm7, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7     /* ps */

    /* if (qs >= 0.0) left star */
    vcmplesd %xmm0, %xmm14, %xmm11  /* 0.0 <= qs */
    vmovmskpd %xmm11, %eax
    testl   $1, %eax
    jnz     .Lstar_left

    /* else if (SR >= 0.0) right star, else F = FR */
    vcmplesd %xmm13, %xmm14, %xmm11 /* 0.0 <= SR */
    vmovmskpd %xmm11, %eax
    testl   $1, %eax
    jz      .Lcopy_FR

    /* ---- right star state ---- */
    vsubsd  %xmm0, %xmm13, %xmm8    /* dR = SR - qs */
    vdivsd  %xmm8, %xmm9, %xmm11    /* nR/dR */

    vmovsd  80(%rsp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 160(%rsp)        /* US0 */
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 168(%rsp)        /* US1 = US0*qs */
    vmovsd  96(%rsp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 176(%rsp)        /* US2 */
    vmovsd  104(%rsp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 184(%rsp)        /* US3 */
    vmovsd  112(%rsp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1    /* UR4*nR/dR */
    vmulsd  %xmm0, %xmm7, %xmm2     /* ps*qs */
    vmulsd  %xmm5, %xmm6, %xmm3     /* pR*uR */
    vsubsd  %xmm3, %xmm2, %xmm2
    vdivsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, 192(%rsp)        /* US4 */

    /* F[v] = FR[v] + SR*(US[v] - UR[v]) */
    movq    $80, %rdi               /* offset of U  = UR */
    movq    $120, %rsi              /* offset of FF = FR */
    vmovapd %xmm13, %xmm12          /* S = SR */
    jmp     .Lstar_combine

.Lstar_left:
    vsubsd  %xmm0, %xmm12, %xmm8    /* dL = SL - qs */
    vdivsd  %xmm8, %xmm10, %xmm11   /* nL/dL */

    vmovsd  0(%rsp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 160(%rsp)        /* US0 */
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 168(%rsp)        /* US1 */
    vmovsd  16(%rsp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 176(%rsp)        /* US2 */
    vmovsd  24(%rsp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 184(%rsp)        /* US3 */
    vmovsd  32(%rsp), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1    /* UL4*nL/dL */
    vmulsd  %xmm0, %xmm7, %xmm2     /* ps*qs */
    vmulsd  8(%r9), %xmm3, %xmm3    /* pL*uL */
    vsubsd  %xmm3, %xmm2, %xmm2
    vdivsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, 192(%rsp)        /* US4 */

    /* F[v] = FL[v] + SL*(US[v] - UL[v]) */
    xorl    %edi, %edi              /* offset of U  = UL */
    movq    $40, %rsi               /* offset of FF = FL */
    /* S = SL already in xmm12 */

.Lstar_combine:
    leaq    (%rsp,%rdi), %r9        /* U  */
    leaq    (%rsp,%rsi), %r10       /* FF */
    xorl    %eax, %eax
.Lstar_v:
    vmovsd  160(%rsp,%rax,8), %xmm0 /* US[v] */
    vmovsd  (%r9,%rax,8), %xmm1     /* U[v]  */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  (%r10,%rax,8), %xmm1    /* FF[v] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    addq    $1, %rax
    cmpq    $5, %rax
    jl      .Lstar_v

.Lnext:
    addq    $1, %r12
    jmp     .Lloop

.Ldone:
    leaq    -40(%rbp), %rsp         /* undo aligned frame */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
