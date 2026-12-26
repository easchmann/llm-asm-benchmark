    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* 
   spark_riemann(long n, const double *qm, const double *qp,
                 const long *shock, long hybrid, double tiny, double *flux)
   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, r9 = tiny,
   stack: flux at 8(%rsp) after return address
*/

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $200, %rsp          /* local storage, aligned */

    /* Load arguments into non-volatile registers */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* qm */
    movq    %rdx, %r14          /* qp */
    movq    %rcx, %r15          /* shock */
    movq    %r8, %rbx           /* hybrid */
    movsd   %xmm0, 16(%rsp)     /* tiny */
    movq    16(%rbp), %rax      /* flux (after 5 pushed regs + rbp) */
    movq    %rax, 24(%rsp)      /* flux */

    /* For each face f = 0 .. n */
    xorl    %r10d, %r10d        /* f = 0 */

.Lface_loop:
    cmpq    %r12, %r10
    jg      .Ldone

    /* Calculate pointers: L = qp + 7*f, R = qm + 7*(f+1), F = flux + 5*f */
    movq    %r10, %rax
    imulq   $7, %rax, %rax
    leaq    (%r14,%rax,8), %r11 /* L */
    movq    %r10, %rax
    incq    %rax
    imulq   $7, %rax, %rax
    leaq    (%r13,%rax,8), %rdi /* R */
    movq    %r10, %rax
    imulq   $5, %rax, %rax
    movq    24(%rsp), %rcx
    leaq    (%rcx,%rax,8), %rsi /* F */

    /* Load L and R data */
    movsd   0(%r11), %xmm0      /* rL */
    movsd   8(%r11), %xmm1      /* uL */
    movsd   16(%r11), %xmm2     /* vL */
    movsd   24(%r11), %xmm3     /* wL */
    movsd   32(%r11), %xmm4     /* pL */
    movsd   40(%r11), %xmm5     /* gL */
    movsd   48(%r11), %xmm6     /* eL */

    movsd   0(%rdi), %xmm7      /* rR */
    movsd   8(%rdi), %xmm8      /* uR */
    movsd   16(%rdi), %xmm9     /* vR */
    movsd   24(%rdi), %xmm10    /* wR */
    movsd   32(%rdi), %xmm11    /* pR */
    movsd   40(%rdi), %xmm12    /* gR */
    movsd   48(%rdi), %xmm13    /* eR */

    /* Check tiny condition: if (rL<tiny && rL>0) || (rR<tiny && rR>0) || ... */
    movsd   16(%rsp), %xmm14    /* tiny */
    xorpd   %xmm15, %xmm15
    /* rL check */
    ucomisd %xmm14, %xmm0
    jae     .Lskip_rL_check
    ucomisd %xmm15, %xmm0
    ja      .Ltiny_set_zero
.Lskip_rL_check:
    /* rR check */
    ucomisd %xmm14, %xmm7
    jae     .Lskip_rR_check
    ucomisd %xmm15, %xmm7
    ja      .Ltiny_set_zero
.Lskip_rR_check:
    /* pL check */
    ucomisd %xmm14, %xmm4
    jae     .Lskip_pL_check
    ucomisd %xmm15, %xmm4
    ja      .Ltiny_set_zero
.Lskip_pL_check:
    /* pR check */
    ucomisd %xmm14, %xmm11
    jae     .Ltiny_ok
    ucomisd %xmm15, %xmm11
    ja      .Ltiny_set_zero
    jmp     .Ltiny_ok

.Ltiny_set_zero:
    /* set F[0..4] = 0 */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%rsi)
    movsd   %xmm0, 8(%rsi)
    movsd   %xmm0, 16(%rsi)
    movsd   %xmm0, 24(%rsi)
    movsd   %xmm0, 32(%rsi)
    jmp     .Lnext_face

.Ltiny_ok:
    /* Compute cL = sqrt(gL*pL/rL) */
    movsd   %xmm5, %xmm15
    mulsd   %xmm4, %xmm15
    divsd   %xmm0, %xmm15
    sqrtsd  %xmm15, %xmm15
    /* Compute cR = sqrt(gR*pR/rR) */
    movsd   %xmm12, %xmm14
    mulsd   %xmm11, %xmm14
    divsd   %xmm7, %xmm14
    sqrtsd  %xmm14, %xmm14

    /* SL = min(uL-cL, uR-cR) */
    movapd  %xmm1, %xmm0
    subsd   %xmm15, %xmm0
    movapd  %xmm8, %xmm1
    subsd   %xmm14, %xmm1
    minsd   %xmm1, %xmm0           /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movapd  %xmm1, %xmm2
    movsd   8(%r11), %xmm1
    addsd   %xmm15, %xmm1
    movsd   8(%rdi), %xmm3
    addsd   %xmm14, %xmm3
    maxsd   %xmm3, %xmm1           /* SR */
    movapd  %xmm1, %xmm2           /* SR */

    /* Compute u2L = uL^2+vL^2+wL^2 */
    movsd   8(%r11), %xmm3
    mulsd   %xmm3, %xmm3
    movsd   16(%r11), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   24(%r11), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3           /* u2L */

    /* Compute u2R */
    movsd   8(%rdi), %xmm4
    mulsd   %xmm4, %xmm4
    movsd   16(%rdi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   24(%rdi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4           /* u2R */

    /* UL[] - store at 32(%rsp) */
    movsd   0(%r11), %xmm5
    movsd   %xmm5, 32(%rsp)        /* UL[0] = rL */
    movsd   8(%r11), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 40(%rsp)        /* UL[1] = rL*uL */
    movsd   16(%r11), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 48(%rsp)        /* UL[2] = rL*vL */
    movsd   24(%r11), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 56(%rsp)        /* UL[3] = rL*wL */
    /* 0.5 * rL * u2L + eL */
    movsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm6           /* rL*u2L */
    mulsd   .Lhalf(%rip), %xmm6    /* 0.5*rL*u2L */
    addsd   48(%r11), %xmm6        /* + eL */
    movsd   %xmm6, 64(%rsp)        /* UL[4] */

    /* UR[] - store at 72(%rsp) */
    movsd   0(%rdi), %xmm5
    movsd   %xmm5, 72(%rsp)        /* UR[0] = rR */
    movsd   8(%rdi), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 80(%rsp)        /* UR[1] = rR*uR */
    movsd   16(%rdi), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 88(%rsp)        /* UR[2] = rR*vR */
    movsd   24(%rdi), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 96(%rsp)        /* UR[3] = rR*wR */
    movsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm6           /* rR*u2R */
    mulsd   .Lhalf(%rip), %xmm6    /* 0.5*rR*u2R */
    addsd   48(%rdi), %xmm6        /* + eR */
    movsd   %xmm6, 104(%rsp)       /* UR[4] */

    /* FL[] – store at 112(%rsp) */
    movsd   0(%r11), %xmm5
    movsd   8(%r11), %xmm6
    mulsd   %xmm5, %xmm6           /* rL*uL */
    movsd   %xmm6, 112(%rsp)       /* FL[0] */
    movapd  %xmm6, %xmm7
    mulsd   8(%r11), %xmm7
    addsd   32(%r11), %xmm7
    movsd   %xmm7, 120(%rsp)       /* FL[1] */
    movapd  %xmm6, %xmm7
    mulsd   16(%r11), %xmm7
    movsd   %xmm7, 128(%rsp)       /* FL[2] */
    movapd  %xmm6, %xmm7
    mulsd   24(%r11), %xmm7
    movsd   %xmm7, 136(%rsp)       /* FL[3] */
    movsd   64(%rsp), %xmm7
    addsd   32(%r11), %xmm7
    mulsd   8(%r11), %xmm7
    movsd   %xmm7, 144(%rsp)       /* FL[4] */

    /* FR[] - store at 152(%rsp) */
    movsd   0(%rdi), %xmm5
    movsd   8(%rdi), %xmm6
    mulsd   %xmm5, %xmm6           /* rR*uR */
    movsd   %xmm6, 152(%rsp)       /* FR[0] */
    movapd  %xmm6, %xmm7
    mulsd   8(%rdi), %xmm7
    addsd   32(%rdi), %xmm7
    movsd   %xmm7, 160(%rsp)       /* FR[1] */
    movapd  %xmm6, %xmm7
    mulsd   16(%rdi), %xmm7
    movsd   %xmm7, 168(%rsp)       /* FR[2] */
    movapd  %xmm6, %xmm7
    mulsd   24(%rdi), %xmm7
    movsd   %xmm7, 176(%rsp)       /* FR[3] */
    movsd   104(%rsp), %xmm7
    addsd   32(%rdi), %xmm7
    mulsd   8(%rdi), %xmm7
    movsd   %xmm7, 184(%rsp)       /* FR[4] */

    /* Hybrid branch */
    cmpq    $0, %rbx
    je      .Lnot_hybrid

    /* check shock[f] or shock[f+1] */
    movq    (%r15,%r10,8), %rax
    testq   %rax, %rax
    jne     .Lhybrid_shock
    movq    8(%r15,%r10,8), %rax
    testq   %rax, %rax
    je      .Lnot_hybrid
.Lhybrid_shock:
    /* SL > 0? */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Luse_FL_hybrid
    /* SR < 0? */
    ucomisd %xmm1, %xmm2
    jb      .Luse_FR_hybrid
    /* else: mixed flux */
    movsd   %xmm2, %xmm9          /* SR */
    subsd   %xmm0, %xmm9          /* SR - SL */
    movsd   %xmm9, 192(%rsp)      /* save (SR-SL) */
    /* compute numerator per v */
    xorl    %eax, %eax
.Lhybrid_loop:
    movsd   112(%rsp,%rax,8), %xmm12 /* FL[v] */
    movsd   152(%rsp,%rax,8), %xmm13 /* FR[v] */
    movapd  %xmm2, %xmm14         /* SR */
    mulsd   %xmm12, %xmm14        /* SR*FL */
    movapd  %xmm0, %xmm15         /* SL */
    mulsd   %xmm13, %xmm15        /* SL*FR */
    subsd   %xmm15, %xmm14        /* SR*FL - SL*FR */
    movapd  %xmm0, %xmm15         /* SL */
    mulsd   %xmm2, %xmm15         /* SL*SR */
    movsd   72(%rsp,%rax,8), %xmm13 /* UR[v] */
    subsd   32(%rsp,%rax,8), %xmm13  /* UR-UL */
    mulsd   %xmm13, %xmm15        /* SL*SR*(UR-UL) */
    addsd   %xmm15, %xmm14        /* full numerator */
    divsd   192(%rsp), %xmm14     /* / (SR-SL) */
    movsd   %xmm14, 0(%rsi,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jne     .Lhybrid_loop
    jmp     .Lnext_face

.Luse_FL_hybrid:
    /* copy FL to F */
    movsd   112(%rsp), %xmm0
    movsd   120(%rsp), %xmm1
    movsd   128(%rsp), %xmm2
    movsd   136(%rsp), %xmm3
    movsd   144(%rsp), %xmm4
    movsd   %xmm0, 0(%rsi)
    movsd   %xmm1, 8(%rsi)
    movsd   %xmm2, 16(%rsi)
    movsd   %xmm3, 24(%rsi)
    movsd   %xmm4, 32(%rsi)
    jmp     .Lnext_face

.Luse_FR_hybrid:
    movsd   152(%rsp), %xmm0
    movsd   160(%rsp), %xmm1
    movsd   168(%rsp), %xmm2
    movsd   176(%rsp), %xmm3
    movsd   184(%rsp), %xmm4
    movsd   %xmm0, 0(%rsi)
    movsd   %xmm1, 8(%rsi)
    movsd   %xmm2, 16(%rsi)
    movsd   %xmm3, 24(%rsi)
    movsd   %xmm4, 32(%rsi)
    jmp     .Lnext_face

.Lnot_hybrid:
    /* SL >= 0? */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Luse_FL_plain

    /* compute qs */
    movsd   8(%rdi), %xmm1        /* uR */
    movapd  %xmm2, %xmm3
    subsd   %xmm1, %xmm3          /* SR-uR */
    movsd   0(%rdi), %xmm4        /* rR */
    mulsd   %xmm4, %xmm3          /* rR*(SR-uR) */
    movsd   8(%r11), %xmm5        /* uL */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6          /* SL-uL */
    movsd   0(%r11), %xmm7        /* rL */
    mulsd   %xmm7, %xmm6          /* rL*(SL-uL) */
    subsd   %xmm6, %xmm3          /* denom: rR*(SR-uR)-rL*(SL-uL) */
    /* numerator */
    movsd   8(%rdi), %xmm8
    mulsd   %xmm4, %xmm8          /* rR*uR */
    movapd  %xmm2, %xmm9
    subsd   %xmm1, %xmm9          /* SR-uR */
    mulsd   %xmm8, %xmm9          /* rR*uR*(SR-uR) */
    movsd   8(%r11), %xmm10
    mulsd   %xmm7, %xmm10         /* rL*uL */
    movapd  %xmm0, %xmm11
    subsd   %xmm5, %xmm11         /* SL-uL */
    mulsd   %xmm10, %xmm11        /* rL*uL*(SL-uL) */
    subsd   %xmm11, %xmm9
    addsd   32(%r11), %xmm9       /* +pL */
    subsd   32(%rdi), %xmm9       /* -pR */
    divsd   %xmm3, %xmm9          /* qs */

    /* ps = rL*nL*(qs-uL)+pL */
    movapd  %xmm0, %xmm10
    subsd   %xmm5, %xmm10         /* nL = SL-uL */
    movapd  %xmm9, %xmm11
    subsd   %xmm5, %xmm11         /* qs-uL */
    mulsd   %xmm10, %xmm11
    mulsd   %xmm7, %xmm11         /* rL*nL*(qs-uL) */
    addsd   32(%r11), %xmm11      /* ps */

    /* Branch on qs >= 0 */
    xorpd   %xmm12, %xmm12
    ucomisd %xmm12, %xmm9
    jb      .Lqs_negative

    /* S = SL, U=UL, FF=FL */
    movapd  %xmm0, %xmm13         /* S */
    movapd  %xmm10, %xmm14        /* nL */
    movapd  %xmm9, %xmm15
    subsd   %xmm0, %xmm15         /* qs - SL */
    /* US[0] = UL[0]*nL/(SL-qs) = UL[0]*nL/(- (qs-SL)) */
    movsd   32(%rsp), %xmm0
    mulsd   %xmm14, %xmm0
    divsd   %xmm15, %xmm0         /* US[0] */
    movsd   %xmm0, 192(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   %xmm9, %xmm1          /* US[1] */
    movsd   %xmm1, 200(%rsp)
    movsd   48(%rsp), %xmm1
    mulsd   %xmm14, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, 208(%rsp)      /* US[2] */
    movsd   56(%rsp), %xmm1
    mulsd   %xmm14, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, 216(%rsp)      /* US[3] */
    movsd   64(%rsp), %xmm1
    mulsd   %xmm14, %xmm1
    divsd   %xmm15, %xmm1
    movapd  %xmm11, %xmm2
    mulsd   %xmm9, %xmm2
    movsd   32(%r11), %xmm3      /* pL */
    mulsd   8(%r11), %xmm3       /* pL*uL */
    subsd   %xmm3, %xmm2         /* ps*qs - pL*uL */
    divsd   %xmm15, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 224(%rsp)     /* US[4] */

    /* F = FF + S*(US-U) */
    xorl    %eax, %eax
.Lflux_calc_plain1:
    movsd   112(%rsp,%rax,8), %xmm0 /* FL[v] */
    movsd   192(%rsp,%rax,8), %xmm1 /* US[v] */
    subsd   32(%rsp,%rax,8), %xmm1 /* US-UL */
    mulsd   %xmm13, %xmm1         /* S*(US-UL) */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rsi,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jne     .Lflux_calc_plain1
    jmp     .Lnext_face

.Lqs_negative:
    /* SR >= 0? */
    xorpd   %xmm12, %xmm12
    ucomisd %xmm12, %xmm2
    jb      .Luse_FR_plain

    /* S = SR, U=UR, FF=FR */
    movapd  %xmm2, %xmm13         /* S */
    movapd  %xmm2, %xmm14
    subsd   8(%rdi), %xmm14       /* nR = SR-uR */
    movapd  %xmm9, %xmm15
    subsd   %xmm2, %xmm15         /* qs - SR */
    /* US[0] = UR[0]*nR/(SR-qs) = UR[0]*nR/(- (qs-SR)) */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm14, %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, 192(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, 200(%rsp)
    movsd   88(%rsp), %xmm1
    mulsd   %xmm14, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, 208(%rsp)
    movsd   96(%rsp), %xmm1
    mulsd   %xmm14, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, 216(%rsp)
    movsd   104(%rsp), %xmm1
    mulsd   %xmm14, %xmm1
    divsd   %xmm15, %xmm1
    movapd  %xmm11, %xmm2
    mulsd   %xmm9, %xmm2
    movsd   32(%rdi), %xmm3      /* pR */
    mulsd   8(%rdi), %xmm3       /* pR*uR */
    subsd   %xmm3, %xmm2         /* ps*qs - pR*uR */
    divsd   %xmm15, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 224(%rsp)

    /* F = FR + S*(US-UR) */
    xorl    %eax, %eax
.Lflux_calc_plain2:
    movsd   152(%rsp,%rax,8), %xmm0 /* FR[v] */
    movsd   192(%rsp,%rax,8), %xmm1 /* US[v] */
    subsd   72(%rsp,%rax,8), %xmm1 /* US-UR */
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rsi,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jne     .Lflux_calc_plain2
    jmp     .Lnext_face

.Luse_FL_plain:
    /* copy FL to F */
    movsd   112(%rsp), %xmm0
    movsd   120(%rsp), %xmm1
    movsd   128(%rsp), %xmm2
    movsd   136(%rsp), %xmm3
    movsd   144(%rsp), %xmm4
    movsd   %xmm0, 0(%rsi)
    movsd   %xmm1, 8(%rsi)
    movsd   %xmm2, 16(%rsi)
    movsd   %xmm3, 24(%rsi)
    movsd   %xmm4, 32(%rsi)
    jmp     .Lnext_face

.Luse_FR_plain:
    movsd   152(%rsp), %xmm0
    movsd   160(%rsp), %xmm1
    movsd   168(%rsp), %xmm2
    movsd   176(%rsp), %xmm3
    movsd   184(%rsp), %xmm4
    movsd   %xmm0, 0(%rsi)
    movsd   %xmm1, 8(%rsi)
    movsd   %xmm2, 16(%rsi)
    movsd   %xmm3, 24(%rsi)
    movsd   %xmm4, 32(%rsi)
    jmp     .Lnext_face

.Lnext_face:
    incq    %r10
    jmp     .Lface_loop

.Ldone:
    addq    $200, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5
.Lfunc_end:
    .size spark_riemann, .Lfunc_end - spark_riemann
