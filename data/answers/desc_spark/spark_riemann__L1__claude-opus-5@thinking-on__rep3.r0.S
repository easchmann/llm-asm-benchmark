/* spark_riemann: HLLC / HLLE Riemann solver sweep
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   r9 = flux, xmm0 = tiny
 */

        .text

/* ---- stack frame layout (relative to %rbp) ---------------------------- */
        .equ    FLo, -400               /* F_L[5]                          */
        .equ    FRo, -360               /* F_R[5]                          */
        .equ    ULo, -320               /* U_L[5]                          */
        .equ    URo, -280               /* U_R[5]                          */
        .equ    SLo, -240               /* SL                              */
        .equ    SRo, -232               /* SR                              */
        .equ    SCL, -224               /* rho,u,v,w,p,E  (left)           */
        .equ    SCR, -176               /* rho,u,v,w,p,E  (right)          */

/* ---- per-side state / conserved vector / flux vector ------------------ *
 * bs : base register pointing at the 7 doubles of the state
 * UO : frame offset of U_K[5]
 * FO : frame offset of F_K[5]
 * SO : frame offset of the 6 saved scalars (rho,u,v,w,p,E)
 * clobbers xmm0..xmm7
 */
        .macro  SIDE bs, UO, FO, SO
        movsd   0(\bs),%xmm0                    /* rho */
        movsd   8(\bs),%xmm1                    /* u   */
        movsd   16(\bs),%xmm2                   /* v   */
        movsd   24(\bs),%xmm3                   /* w   */
        movsd   32(\bs),%xmm4                   /* p   */
        /* E = 0.5*rho*(u^2+v^2+w^2) + re */
        movapd  %xmm1,%xmm5
        mulsd   %xmm5,%xmm5
        movapd  %xmm2,%xmm6
        mulsd   %xmm6,%xmm6
        addsd   %xmm6,%xmm5
        movapd  %xmm3,%xmm6
        mulsd   %xmm6,%xmm6
        addsd   %xmm6,%xmm5
        mulsd   %xmm0,%xmm5
        mulsd   .Lhalf(%rip),%xmm5
        addsd   48(\bs),%xmm5                   /* E */
        /* m = rho*u */
        movapd  %xmm0,%xmm6
        mulsd   %xmm1,%xmm6
        /* U = (rho, m, rho*v, rho*w, E) */
        movsd   %xmm0,\UO+0(%rbp)
        movsd   %xmm6,\UO+8(%rbp)
        movapd  %xmm0,%xmm7
        mulsd   %xmm2,%xmm7
        movsd   %xmm7,\UO+16(%rbp)
        movapd  %xmm0,%xmm7
        mulsd   %xmm3,%xmm7
        movsd   %xmm7,\UO+24(%rbp)
        movsd   %xmm5,\UO+32(%rbp)
        /* F = (m, m*u+p, m*v, m*w, (E+p)*u) */
        movsd   %xmm6,\FO+0(%rbp)
        movapd  %xmm6,%xmm7
        mulsd   %xmm1,%xmm7
        addsd   %xmm4,%xmm7
        movsd   %xmm7,\FO+8(%rbp)
        movapd  %xmm6,%xmm7
        mulsd   %xmm2,%xmm7
        movsd   %xmm7,\FO+16(%rbp)
        movapd  %xmm6,%xmm7
        mulsd   %xmm3,%xmm7
        movsd   %xmm7,\FO+24(%rbp)
        movapd  %xmm5,%xmm7
        addsd   %xmm4,%xmm7
        mulsd   %xmm1,%xmm7
        movsd   %xmm7,\FO+32(%rbp)
        /* saved scalars */
        movsd   %xmm0,\SO+0(%rbp)
        movsd   %xmm1,\SO+8(%rbp)
        movsd   %xmm2,\SO+16(%rbp)
        movsd   %xmm3,\SO+24(%rbp)
        movsd   %xmm4,\SO+32(%rbp)
        movsd   %xmm5,\SO+40(%rbp)
        .endm

/* ---- "is it a vacuum-ish value?" test --------------------------------- *
 * r : register holding the value, xmm14 = 0.0, xmm15 = tiny
 */
        .macro  CHKSMALL r
        ucomisd %xmm14,\r
        jbe     9f
        ucomisd %xmm15,\r
        jb      .Lzero
9:
        .endm

        .globl  spark_riemann
        .type   spark_riemann,@function
spark_riemann:
        pushq   %rbp
        movq    %rsp,%rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        subq    $384,%rsp

        movapd  %xmm0,%xmm15                    /* tiny */
        xorpd   %xmm14,%xmm14                   /* 0.0  */
        xorq    %r10,%r10                       /* f = 0 */

/* ====================== face loop ===================================== */
.Lloop:
        /* L state = qp + 56*f ; R state = qm + 56*(f+1) */
        movq    %r10,%rax
        imulq   $56,%rax,%rax
        leaq    (%rdx,%rax),%rbx                /* L */
        leaq    56(%rsi,%rax),%r12              /* R */
        /* flux row = flux + 40*f */
        movq    %r10,%rax
        imulq   $40,%rax,%rax
        leaq    (%r9,%rax),%r13

        /* ---- small-value bail-out ---- */
        movsd   0(%rbx),%xmm0                   /* rho_L */
        movsd   32(%rbx),%xmm1                  /* p_L   */
        movsd   0(%r12),%xmm2                   /* rho_R */
        movsd   32(%r12),%xmm3                  /* p_R   */
        CHKSMALL %xmm0
        CHKSMALL %xmm1
        CHKSMALL %xmm2
        CHKSMALL %xmm3

        /* ---- per-side conserved / flux vectors ---- */
        SIDE    %rbx, ULo, FLo, SCL
        SIDE    %r12, URo, FRo, SCR

        /* ---- sound speeds and wave speeds ---- */
        movsd   40(%rbx),%xmm0                  /* gamma_L */
        mulsd   32(%rbx),%xmm0
        divsd   0(%rbx),%xmm0
        sqrtsd  %xmm0,%xmm0                     /* c_L */
        movsd   40(%r12),%xmm1                  /* gamma_R */
        mulsd   32(%r12),%xmm1
        divsd   0(%r12),%xmm1
        sqrtsd  %xmm1,%xmm1                     /* c_R */
        movsd   8(%rbx),%xmm2                   /* u_L */
        movsd   8(%r12),%xmm3                   /* u_R */
        movapd  %xmm2,%xmm4
        subsd   %xmm0,%xmm4                     /* u_L - c_L */
        movapd  %xmm3,%xmm5
        subsd   %xmm1,%xmm5                     /* u_R - c_R */
        minsd   %xmm5,%xmm4
        movsd   %xmm4,SLo(%rbp)
        addsd   %xmm0,%xmm2                     /* u_L + c_L */
        addsd   %xmm1,%xmm3                     /* u_R + c_R */
        maxsd   %xmm3,%xmm2
        movsd   %xmm2,SRo(%rbp)

        /* ---- pick solver ---- */
        testq   %r8,%r8
        jz      .Lhllc
        cmpq    $0,(%rcx,%r10,8)                /* shock of cell f-1 */
        jne     .Lhlle
        cmpq    $0,8(%rcx,%r10,8)               /* shock of cell f   */
        jne     .Lhlle

/* ====================== HLLC ========================================== */
.Lhllc:
        movsd   SLo(%rbp),%xmm0
        ucomisd %xmm14,%xmm0
        jae     .LcopyFL                        /* SL >= 0 */
        movsd   SRo(%rbp),%xmm1

        movapd  %xmm0,%xmm2
        subsd   SCL+8(%rbp),%xmm2               /* aL = SL - u_L */
        movapd  %xmm1,%xmm3
        subsd   SCR+8(%rbp),%xmm3               /* aR = SR - u_R */

        movsd   SCR+0(%rbp),%xmm4               /* rho_R */
        movapd  %xmm4,%xmm5
        mulsd   SCR+8(%rbp),%xmm5
        mulsd   %xmm3,%xmm5                     /* rho_R*u_R*aR */
        movsd   SCL+0(%rbp),%xmm6               /* rho_L */
        movapd  %xmm6,%xmm7
        mulsd   SCL+8(%rbp),%xmm7
        mulsd   %xmm2,%xmm7                     /* rho_L*u_L*aL */
        subsd   %xmm7,%xmm5
        addsd   SCL+32(%rbp),%xmm5              /* + p_L */
        subsd   SCR+32(%rbp),%xmm5              /* - p_R  -> numerator */

        mulsd   %xmm3,%xmm4                     /* rho_R*aR */
        movapd  %xmm6,%xmm8
        mulsd   %xmm2,%xmm8                     /* rho_L*aL */
        subsd   %xmm8,%xmm4                     /* denominator */
        divsd   %xmm4,%xmm5                     /* qs */

        movapd  %xmm5,%xmm9
        subsd   SCL+8(%rbp),%xmm9               /* qs - u_L */
        mulsd   %xmm8,%xmm9
        addsd   SCL+32(%rbp),%xmm9              /* ps */

        ucomisd %xmm14,%xmm5
        jae     .Lhllc_L                        /* qs >= 0 */
        ucomisd %xmm14,%xmm1
        jb      .LcopyFR                        /* SR < 0  */
        leaq    URo(%rbp),%r11
        leaq    FRo(%rbp),%r14
        leaq    SCR(%rbp),%rbx
        movapd  %xmm1,%xmm10                    /* S = SR */
        jmp     .Lhllc_star
.Lhllc_L:
        leaq    ULo(%rbp),%r11
        leaq    FLo(%rbp),%r14
        leaq    SCL(%rbp),%rbx
        movapd  %xmm0,%xmm10                    /* S = SL */

.Lhllc_star:
        /* xmm5 = qs, xmm9 = ps, xmm10 = S */
        movapd  %xmm10,%xmm11
        subsd   %xmm5,%xmm11                    /* d = S - qs */
        movsd   0(%rbx),%xmm12                  /* rho_K */
        movapd  %xmm10,%xmm13
        subsd   8(%rbx),%xmm13                  /* S - u_K */
        divsd   %xmm11,%xmm13                   /* t = (S-u_K)/d */

        /* component 0 */
        movapd  %xmm12,%xmm2
        mulsd   %xmm13,%xmm2                    /* Us0 = rho_K*t */
        movapd  %xmm2,%xmm3
        subsd   0(%r11),%xmm3
        mulsd   %xmm10,%xmm3
        addsd   0(%r14),%xmm3
        movsd   %xmm3,0(%r13)
        /* component 1 */
        movapd  %xmm2,%xmm3
        mulsd   %xmm5,%xmm3                     /* Us1 = Us0*qs */
        subsd   8(%r11),%xmm3
        mulsd   %xmm10,%xmm3
        addsd   8(%r14),%xmm3
        movsd   %xmm3,8(%r13)
        /* component 2 */
        movapd  %xmm12,%xmm3
        mulsd   16(%rbx),%xmm3                  /* rho_K*v_K */
        mulsd   %xmm13,%xmm3
        subsd   16(%r11),%xmm3
        mulsd   %xmm10,%xmm3
        addsd   16(%r14),%xmm3
        movsd   %xmm3,16(%r13)
        /* component 3 */
        movapd  %xmm12,%xmm3
        mulsd   24(%rbx),%xmm3                  /* rho_K*w_K */
        mulsd   %xmm13,%xmm3
        subsd   24(%r11),%xmm3
        mulsd   %xmm10,%xmm3
        addsd   24(%r14),%xmm3
        movsd   %xmm3,24(%r13)
        /* component 4 */
        movsd   40(%rbx),%xmm3                  /* E_K */
        mulsd   %xmm13,%xmm3                    /* E_K*t */
        movapd  %xmm9,%xmm4
        mulsd   %xmm5,%xmm4                     /* ps*qs */
        movsd   32(%rbx),%xmm6                  /* p_K */
        mulsd   8(%rbx),%xmm6                   /* p_K*u_K */
        subsd   %xmm6,%xmm4
        divsd   %xmm11,%xmm4
        addsd   %xmm4,%xmm3                     /* Us4 */
        subsd   32(%r11),%xmm3
        mulsd   %xmm10,%xmm3
        addsd   32(%r14),%xmm3
        movsd   %xmm3,32(%r13)
        jmp     .Lnext

/* ====================== HLLE ========================================== */
.Lhlle:
        movsd   SLo(%rbp),%xmm0
        ucomisd %xmm14,%xmm0
        ja      .LcopyFL                        /* SL > 0 */
        movsd   SRo(%rbp),%xmm1
        ucomisd %xmm14,%xmm1
        jb      .LcopyFR                        /* SR < 0 */
        movapd  %xmm1,%xmm2
        subsd   %xmm0,%xmm2                     /* SR - SL */
        movapd  %xmm1,%xmm3
        mulsd   %xmm0,%xmm3                     /* SR * SL */
        xorl    %eax,%eax
.Lhlle_lp:
        movsd   FLo(%rbp,%rax,8),%xmm4
        mulsd   %xmm1,%xmm4                     /* SR*F_L */
        movsd   FRo(%rbp,%rax,8),%xmm5
        mulsd   %xmm0,%xmm5                     /* SL*F_R */
        subsd   %xmm5,%xmm4
        movsd   URo(%rbp,%rax,8),%xmm6
        subsd   ULo(%rbp,%rax,8),%xmm6          /* U_R - U_L */
        mulsd   %xmm3,%xmm6
        addsd   %xmm6,%xmm4
        divsd   %xmm2,%xmm4
        movsd   %xmm4,(%r13,%rax,8)
        incq    %rax
        cmpq    $5,%rax
        jb      .Lhlle_lp
        jmp     .Lnext

/* ====================== simple copies ================================= */
.LcopyFL:
        xorl    %eax,%eax
1:      movsd   FLo(%rbp,%rax,8),%xmm0
        movsd   %xmm0,(%r13,%rax,8)
        incq    %rax
        cmpq    $5,%rax
        jb      1b
        jmp     .Lnext

.LcopyFR:
        xorl    %eax,%eax
1:      movsd   FRo(%rbp,%rax,8),%xmm0
        movsd   %xmm0,(%r13,%rax,8)
        incq    %rax
        cmpq    $5,%rax
        jb      1b
        jmp     .Lnext

.Lzero:
        movsd   %xmm14,0(%r13)
        movsd   %xmm14,8(%r13)
        movsd   %xmm14,16(%r13)
        movsd   %xmm14,24(%r13)
        movsd   %xmm14,32(%r13)

.Lnext:
        incq    %r10
        cmpq    %rdi,%r10
        jle     .Lloop

        leaq    -32(%rbp),%rsp
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_riemann,.-spark_riemann

        .section .rodata
        .align  8
.Lhalf: .double 0.5

        .section .note.GNU-stack,"",@progbits
