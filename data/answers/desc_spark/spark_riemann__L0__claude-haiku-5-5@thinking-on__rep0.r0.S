/* spark_riemann: HLL/HLLC-style Riemann flux, x86-64 SysV, GNU as (AT&T).
 * Scalar SSE2 only, no calls, no AVX-512.
 *
 * Arguments:
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text

/* Early-out test: if (x < tiny && x > 0) goto .Lzero */
    .macro CHK x
    ucomisd \x, %xmm15          /* flags = tiny - x */
    jbe 1f                      /* not (tiny > x)  or unordered */
    ucomisd %xmm14, \x          /* flags = x - 0 */
    jbe 1f
    jmp .Lzero
1:
    .endm

/* Compute left/right state arrays and physical flux.
 * \pslot : stack slot holding the state pointer (L or R)
 * \uo    : stack offset of conserved array U[5]
 * \fo    : stack offset of flux array F[5]
 * Clobbers rax, xmm0..xmm9.
 */
    .macro STATE pslot, uo, fo
    movq \pslot(%rsp), %rax
    movsd 0(%rax), %xmm0        /* rho */
    movsd 8(%rax), %xmm1        /* ux  */
    movsd 16(%rax), %xmm2       /* vy  */
    movsd 24(%rax), %xmm3       /* vz  */
    movsd 32(%rax), %xmm4       /* p   */
    movsd 48(%rax), %xmm5       /* rhoe */

    movapd %xmm1, %xmm6
    mulsd %xmm1, %xmm6          /* ux*ux */
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7          /* vy*vy */
    addsd %xmm7, %xmm6          /* ux^2+vy^2 */
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7          /* vz*vz */
    addsd %xmm7, %xmm6          /* u2 */

    movapd %xmm0, %xmm7
    mulsd .Lhalf(%rip), %xmm7   /* 0.5*rho */
    mulsd %xmm6, %xmm7          /* (0.5*rho)*u2 */
    addsd %xmm5, %xmm7          /* U4 = ... + rhoe */

    movsd %xmm0, \uo+0(%rsp)   /* U0 = rho */
    movapd %xmm0, %xmm8
    mulsd %xmm1, %xmm8          /* rho*ux = U1 = F0 */
    movsd %xmm8, \uo+8(%rsp)
    movapd %xmm0, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, \uo+16(%rsp)   /* U2 */
    movapd %xmm0, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, \uo+24(%rsp)   /* U3 */
    movsd %xmm7, \uo+32(%rsp)   /* U4 */

    movsd %xmm8, \fo+0(%rsp)    /* F0 */
    movapd %xmm8, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, \fo+8(%rsp)    /* F1 = F0*ux + p */
    movapd %xmm8, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, \fo+16(%rsp)   /* F2 */
    movapd %xmm8, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, \fo+24(%rsp)   /* F3 */
    movapd %xmm7, %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, \fo+32(%rsp)   /* F4 = (U4+p)*ux */
    .endm

/* Copy 5 doubles from stack[\base + ofs] to flux (rdi = F ptr). */
    .macro CPY ofs, base
    movsd \base+\ofs(%rsp), %xmm0
    movsd %xmm0, \ofs(%rdi)
    .endm

/* One component of the HLLC-like shock branch (HLL average). */
    .macro HLLV ofs
    movapd %xmm1, %xmm4
    mulsd \ofs+80(%rsp), %xmm4      /* SR*FL[v] */
    movapd %xmm0, %xmm5
    mulsd \ofs+120(%rsp), %xmm5     /* SL*FR[v] */
    subsd %xmm5, %xmm4
    movsd \ofs+40(%rsp), %xmm5      /* UR[v] */
    subsd \ofs(%rsp), %xmm5         /* UR[v]-UL[v] */
    mulsd %xmm2, %xmm5              /* *(SR*SL) */
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4              /* / (SR-SL) */
    movsd %xmm4, \ofs(%rdi)
    .endm

/* F[v] = FF[v] + S*(US[v]-U[v]); r10 = U base offset, r9 = FF base offset */
    .macro FINV ofs
    movsd 160+\ofs(%rsp), %xmm1     /* US[v] */
    subsd \ofs(%rsp,%r10,1), %xmm1  /* - U[v] */
    mulsd %xmm0, %xmm1              /* * S */
    addsd \ofs(%rsp,%r9,1), %xmm1   /* + FF[v] */
    movsd %xmm1, \ofs(%rdi)
    .endm

    .globl spark_riemann
    .type  spark_riemann, @function
spark_riemann:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $328, %rsp

    /* Stack layout:
     *   0..39   UL[5]     40..79  UR[5]
     *   80..119 FL[5]     120..159 FR[5]
     *   160..199 US[5]
     *   248 SL, 256 SR, 264 qs, 272 S, 280 ps
     *   296 Lptr, 304 Rptr, 312 Fptr
     */
    movq %rdi, %r12             /* n */
    movq %rsi, %r13             /* qm */
    movq %rdx, %r14             /* qp */
    movq %rcx, %r15             /* shock */
    movq %r8,  %rbp             /* hybrid */
    movq %r9,  %rbx             /* flux */
    movapd %xmm0, %xmm15        /* tiny */
    xorpd %xmm14, %xmm14        /* 0.0 */
    xorq %r11, %r11             /* f = 0 */

.Lloop:
    cmpq %r12, %r11
    jg .Ldone

    /* L = qp + 7f, R = qm + 7(f+1), F = flux + 5f (byte offsets) */
    movq %r11, %rax
    imulq $56, %rax, %rax
    leaq (%r14,%rax), %rsi
    leaq 56(%r13,%rax), %rdx
    movq %rsi, 296(%rsp)
    movq %rdx, 304(%rsp)
    movq %r11, %rax
    imulq $40, %rax, %rax
    leaq (%rbx,%rax), %rdi
    movq %rdi, 312(%rsp)

    /* Early-out tests */
    movq 296(%rsp), %rax
    movq 304(%rsp), %rcx
    movsd 0(%rax), %xmm0        /* rL */
    movsd 32(%rax), %xmm1       /* pL */
    movsd 0(%rcx), %xmm2        /* rR */
    movsd 32(%rcx), %xmm3       /* pR */
    CHK %xmm0
    CHK %xmm1
    CHK %xmm2
    CHK %xmm3

    /* State vectors */
    STATE 296, 0, 80            /* UL, FL */
    STATE 304, 40, 120          /* UR, FR */

    /* cL = sqrt(gamL*pL/rL), cR = sqrt(gamR*pR/rR) */
    movq 296(%rsp), %rax
    movq 304(%rsp), %rcx
    movsd 40(%rax), %xmm0
    mulsd 32(%rax), %xmm0
    divsd 0(%rax), %xmm0
    sqrtsd %xmm0, %xmm0         /* cL */
    movsd 40(%rcx), %xmm1
    mulsd 32(%rcx), %xmm1
    divsd 0(%rcx), %xmm1
    sqrtsd %xmm1, %xmm1         /* cR */

    movsd 8(%rax), %xmm2        /* uL */
    movsd 8(%rcx), %xmm3        /* uR */

    /* SL = (uL-cL < uR-cR) ? uL-cL : uR-cR  == minsd(a,b) */
    movapd %xmm2, %xmm4
    subsd %xmm0, %xmm4
    movapd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    minsd %xmm5, %xmm4
    movsd %xmm4, 248(%rsp)

    /* SR = (uL+cL > uR+cR) ? uL+cL : uR+cR  == maxsd(a,b) */
    movapd %xmm2, %xmm6
    addsd %xmm0, %xmm6
    movapd %xmm3, %xmm7
    addsd %xmm1, %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm6, 256(%rsp)

    /* Hybrid shock branch */
    testq %rbp, %rbp
    jz .Lnoshock
    movq (%r15,%r11,8), %rax
    orq 8(%r15,%r11,8), %rax
    jz .Lnoshock

    movsd 248(%rsp), %xmm0      /* SL */
    ucomisd %xmm14, %xmm0
    ja .Lcopy_fl                /* SL > 0 */
    movsd 256(%rsp), %xmm1      /* SR */
    ucomisd %xmm1, %xmm14
    ja .Lcopy_fr                /* SR < 0 */

    movapd %xmm1, %xmm2
    mulsd %xmm0, %xmm2          /* SR*SL */
    movapd %xmm1, %xmm3
    subsd %xmm0, %xmm3          /* SR-SL */
    movq 312(%rsp), %rdi
    HLLV 0
    HLLV 8
    HLLV 16
    HLLV 24
    HLLV 32
    jmp .Lnext

.Lnoshock:
    /* if (SL >= 0) F = FL */
    movsd 248(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae .Lcopy_fl

    /* qs */
    movq 296(%rsp), %rax
    movq 304(%rsp), %rcx
    movsd 256(%rsp), %xmm8      /* SR */
    movsd 8(%rcx), %xmm9        /* uR */
    movsd 248(%rsp), %xmm10     /* SL */
    movsd 8(%rax), %xmm11       /* uL */
    movsd 0(%rcx), %xmm12       /* rR */
    movsd 0(%rax), %xmm13       /* rL */

    movapd %xmm8, %xmm0
    subsd %xmm9, %xmm0          /* SR-uR */
    movapd %xmm12, %xmm1
    mulsd %xmm9, %xmm1          /* rR*uR */
    mulsd %xmm0, %xmm1          /* A = rR*uR*(SR-uR) */
    movapd %xmm10, %xmm2
    subsd %xmm11, %xmm2         /* SL-uL = nL */
    movapd %xmm13, %xmm3
    mulsd %xmm11, %xmm3         /* rL*uL */
    mulsd %xmm2, %xmm3          /* B = rL*uL*(SL-uL) */
    subsd %xmm3, %xmm1          /* A-B */
    addsd 32(%rax), %xmm1       /* + pL */
    subsd 32(%rcx), %xmm1       /* - pR */
    movapd %xmm12, %xmm4
    mulsd %xmm0, %xmm4          /* rR*(SR-uR) */
    movapd %xmm13, %xmm5
    mulsd %xmm2, %xmm5          /* rL*(SL-uL) */
    subsd %xmm5, %xmm4          /* den */
    divsd %xmm4, %xmm1          /* qs */
    movsd %xmm1, 264(%rsp)

    /* ps = rL*nL*(qs-uL) + pL */
    movapd %xmm13, %xmm6
    mulsd %xmm2, %xmm6          /* rL*nL */
    movapd %xmm1, %xmm7
    subsd %xmm11, %xmm7         /* qs-uL */
    mulsd %xmm7, %xmm6
    addsd 32(%rax), %xmm6       /* ps */
    movsd %xmm6, 280(%rsp)

    movsd 264(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae .LqsPos                 /* qs >= 0 */
    movsd 256(%rsp), %xmm1
    ucomisd %xmm14, %xmm1
    jae .LSRPos                 /* SR >= 0 */
    jmp .Lcopy_fr

.LqsPos:
    movq 296(%rsp), %rax
    movsd 248(%rsp), %xmm0      /* SL = S */
    movsd 8(%rax), %xmm1        /* uL */
    movsd 264(%rsp), %xmm2      /* qs */
    movapd %xmm0, %xmm3
    subsd %xmm1, %xmm3          /* nL */
    movapd %xmm0, %xmm4
    subsd %xmm2, %xmm4          /* dL = SL - qs */

    movsd 0(%rsp), %xmm6        /* UL0 */
    mulsd %xmm3, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, 160(%rsp)      /* US0 */
    movapd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 168(%rsp)      /* US1 = US0*qs */

    movsd 16(%rsp), %xmm7       /* UL2 */
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, 176(%rsp)      /* US2 */

    movsd 24(%rsp), %xmm7       /* UL3 */
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, 184(%rsp)      /* US3 */

    movsd 32(%rsp), %xmm7       /* UL4 */
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7          /* UL4*nL/dL */
    movsd 280(%rsp), %xmm8
    mulsd %xmm2, %xmm8          /* ps*qs */
    movsd 32(%rax), %xmm9       /* pL */
    mulsd %xmm1, %xmm9          /* pL*uL */
    subsd %xmm9, %xmm8
    divsd %xmm4, %xmm8          /* /dL */
    addsd %xmm8, %xmm7
    movsd %xmm7, 192(%rsp)      /* US4 */

    movsd %xmm0, 272(%rsp)      /* S = SL */
    movq $0, %r10               /* U  = UL */
    movq $80, %r9               /* FF = FL */
    jmp .Lfinal

.LSRPos:
    movq 304(%rsp), %rcx
    movsd 256(%rsp), %xmm0      /* SR = S */
    movsd 8(%rcx), %xmm1        /* uR */
    movsd 264(%rsp), %xmm2      /* qs */
    movapd %xmm0, %xmm3
    subsd %xmm1, %xmm3          /* nR */
    movapd %xmm0, %xmm4
    subsd %xmm2, %xmm4          /* dR = SR - qs */

    movsd 40(%rsp), %xmm6       /* UR0 */
    mulsd %xmm3, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, 160(%rsp)      /* US0 */
    movapd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 168(%rsp)      /* US1 */

    movsd 56(%rsp), %xmm7       /* UR2 */
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, 176(%rsp)      /* US2 */

    movsd 64(%rsp), %xmm7       /* UR3 */
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, 184(%rsp)      /* US3 */

    movsd 72(%rsp), %xmm7       /* UR4 */
    mulsd %xmm3, %xmm7
    divsd %xmm4, %xmm7          /* UR4*nR/dR */
    movsd 280(%rsp), %xmm8
    mulsd %xmm2, %xmm8          /* ps*qs */
    movsd 32(%rcx), %xmm9       /* pR */
    mulsd %xmm1, %xmm9          /* pR*uR */
    subsd %xmm9, %xmm8
    divsd %xmm4, %xmm8          /* /dR */
    addsd %xmm8, %xmm7
    movsd %xmm7, 192(%rsp)      /* US4 */

    movsd %xmm0, 272(%rsp)      /* S = SR */
    movq $40, %r10              /* U  = UR */
    movq $120, %r9              /* FF = FR */
    jmp .Lfinal

.Lfinal:
    movsd 272(%rsp), %xmm0      /* S */
    movq 312(%rsp), %rdi
    FINV 0
    FINV 8
    FINV 16
    FINV 24
    FINV 32
    jmp .Lnext

.Lcopy_fl:
    movq 312(%rsp), %rdi
    CPY 0, 80
    CPY 8, 80
    CPY 16, 80
    CPY 24, 80
    CPY 32, 80
    jmp .Lnext

.Lcopy_fr:
    movq 312(%rsp), %rdi
    CPY 0, 120
    CPY 8, 120
    CPY 16, 120
    CPY 24, 120
    CPY 32, 120
    jmp .Lnext

.Lzero:
    movq 312(%rsp), %rdi
    movsd %xmm14, 0(%rdi)
    movsd %xmm14, 8(%rdi)
    movsd %xmm14, 16(%rdi)
    movsd %xmm14, 24(%rdi)
    movsd %xmm14, 32(%rdi)
    jmp .Lnext

.Lnext:
    incq %r11
    jmp .Lloop

.Ldone:
    addq $328, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spark_riemann, .-spark_riemann

    .section .note.GNU-stack,"",@progbits
