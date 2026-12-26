/* spark_riemann: HLLC / HLLE Riemann solver, x86-64 System V, SSE2 scalar.
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux);
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
        .align  16
spark_riemann:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $168, %rsp

/* stack scratch (rsp relative):
 *     0 .. 32  : FL[0..4]   left physical flux
 *    40 .. 72  : FR[0..4]   right physical flux
 *    80 ..112  : UL[0..4]   left conserved vector
 *   120 ..152  : UR[0..4]   right conserved vector
 */

        movapd  %xmm0, %xmm15           /* tiny                           */
        movq    %rdx, %r10              /* L pointer = qp + 56*f          */
        leaq    56(%rsi), %r11          /* R pointer = qm + 56*(f+1)      */
        movq    %r9,  %rbx              /* flux + 40*f                    */
        movq    %rcx, %r12              /* shock + 8*f                    */
        movq    %rdi, %r13              /* n                              */
        xorl    %eax, %eax              /* f = 0                          */

        .align  16
.Lloop:
/* ---- small-value test: min(rL,rR,pL,pR) < tiny  ->  zero flux -------- */
        movsd   0(%r10), %xmm0
        minsd   0(%r11), %xmm0
        minsd   32(%r10), %xmm0
        minsd   32(%r11), %xmm0
        comisd  %xmm15, %xmm0
        jb      .Lzero

/* ---- left state: energy, conserved vector, physical flux ------------- */
        movsd   8(%r10), %xmm2          /* uL */
        movapd  %xmm2, %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r10), %xmm3         /* vL */
        movapd  %xmm3, %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r10), %xmm4         /* wL */
        movapd  %xmm4, %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0            /* u^2+v^2+w^2 */
        mulsd   0(%r10), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   48(%r10), %xmm0
        movapd  %xmm0, %xmm12           /* EL */

        movsd   0(%r10), %xmm5          /* rL */
        movsd   32(%r10), %xmm6         /* pL */
        movsd   %xmm5, 80(%rsp)         /* UL0 = rL */
        movapd  %xmm5, %xmm7
        mulsd   %xmm2, %xmm7            /* rL*uL */
        movsd   %xmm7, 88(%rsp)         /* UL1 */
        movsd   %xmm7, 0(%rsp)          /* FL0 */
        movapd  %xmm5, %xmm1
        mulsd   %xmm3, %xmm1
        movsd   %xmm1, 96(%rsp)         /* UL2 = rL*vL */
        movapd  %xmm5, %xmm1
        mulsd   %xmm4, %xmm1
        movsd   %xmm1, 104(%rsp)        /* UL3 = rL*wL */
        movsd   %xmm12, 112(%rsp)       /* UL4 = EL */
        movapd  %xmm7, %xmm1
        mulsd   %xmm2, %xmm1
        addsd   %xmm6, %xmm1
        movsd   %xmm1, 8(%rsp)          /* FL1 = rL*uL*uL + pL */
        movapd  %xmm7, %xmm1
        mulsd   %xmm3, %xmm1
        movsd   %xmm1, 16(%rsp)         /* FL2 */
        movapd  %xmm7, %xmm1
        mulsd   %xmm4, %xmm1
        movsd   %xmm1, 24(%rsp)         /* FL3 */
        movapd  %xmm12, %xmm1
        addsd   %xmm6, %xmm1
        mulsd   %xmm2, %xmm1
        movsd   %xmm1, 32(%rsp)         /* FL4 = (EL+pL)*uL */

/* ---- right state ----------------------------------------------------- */
        movsd   8(%r11), %xmm2          /* uR */
        movapd  %xmm2, %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r11), %xmm3         /* vR */
        movapd  %xmm3, %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r11), %xmm4         /* wR */
        movapd  %xmm4, %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   0(%r11), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   48(%r11), %xmm0
        movapd  %xmm0, %xmm11           /* ER */

        movsd   0(%r11), %xmm5          /* rR */
        movsd   32(%r11), %xmm6         /* pR */
        movsd   %xmm5, 120(%rsp)        /* UR0 */
        movapd  %xmm5, %xmm7
        mulsd   %xmm2, %xmm7            /* rR*uR */
        movsd   %xmm7, 128(%rsp)        /* UR1 */
        movsd   %xmm7, 40(%rsp)         /* FR0 */
        movapd  %xmm5, %xmm1
        mulsd   %xmm3, %xmm1
        movsd   %xmm1, 136(%rsp)        /* UR2 */
        movapd  %xmm5, %xmm1
        mulsd   %xmm4, %xmm1
        movsd   %xmm1, 144(%rsp)        /* UR3 */
        movsd   %xmm11, 152(%rsp)       /* UR4 */
        movapd  %xmm7, %xmm1
        mulsd   %xmm2, %xmm1
        addsd   %xmm6, %xmm1
        movsd   %xmm1, 48(%rsp)         /* FR1 */
        movapd  %xmm7, %xmm1
        mulsd   %xmm3, %xmm1
        movsd   %xmm1, 56(%rsp)         /* FR2 */
        movapd  %xmm7, %xmm1
        mulsd   %xmm4, %xmm1
        movsd   %xmm1, 64(%rsp)         /* FR3 */
        movapd  %xmm11, %xmm1
        addsd   %xmm6, %xmm1
        mulsd   %xmm2, %xmm1
        movsd   %xmm1, 72(%rsp)         /* FR4 */

/* ---- Davis wave speeds ---------------------------------------------- */
        movsd   40(%r10), %xmm0         /* gL */
        mulsd   32(%r10), %xmm0
        divsd   0(%r10), %xmm0
        sqrtsd  %xmm0, %xmm0            /* aL */
        movsd   40(%r11), %xmm1         /* gR */
        mulsd   32(%r11), %xmm1
        divsd   0(%r11), %xmm1
        sqrtsd  %xmm1, %xmm1            /* aR */
        movsd   8(%r10), %xmm2          /* uL */
        movsd   8(%r11), %xmm3          /* uR */
        movapd  %xmm2, %xmm14
        subsd   %xmm0, %xmm14           /* uL-aL */
        movapd  %xmm3, %xmm4
        subsd   %xmm1, %xmm4            /* uR-aR */
        minsd   %xmm4, %xmm14           /* SL */
        addsd   %xmm2, %xmm0            /* uL+aL */
        addsd   %xmm3, %xmm1            /* uR+aR */
        maxsd   %xmm1, %xmm0
        movapd  %xmm0, %xmm13           /* SR */

/* ---- choose solver -------------------------------------------------- */
        testq   %r8, %r8
        je      .Lhllc
        movq    0(%r12), %rcx
        orq     8(%r12), %rcx
        jne     .Lhlle

/* =========================== HLLC ==================================== */
.Lhllc:
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm14           /* SL >= 0 ? */
        jae     .LcopyFL

        /* a = SR - uR ; b = SL - uL */
        movapd  %xmm13, %xmm0
        subsd   8(%r11), %xmm0          /* a */
        movapd  %xmm14, %xmm1
        subsd   8(%r10), %xmm1          /* b */
        movsd   128(%rsp), %xmm2        /* rR*uR */
        mulsd   %xmm0, %xmm2
        movsd   88(%rsp), %xmm3         /* rL*uL */
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        addsd   32(%r10), %xmm2
        subsd   32(%r11), %xmm2         /* numerator */
        movsd   0(%r11), %xmm4
        mulsd   %xmm0, %xmm4            /* rR*a */
        movsd   0(%r10), %xmm5
        mulsd   %xmm1, %xmm5            /* rL*b */
        subsd   %xmm5, %xmm4            /* denominator */
        divsd   %xmm4, %xmm2
        movapd  %xmm2, %xmm10           /* qs */
        /* ps = (rL*b)*(qs-uL) + pL */
        movapd  %xmm2, %xmm6
        subsd   8(%r10), %xmm6
        mulsd   %xmm5, %xmm6
        addsd   32(%r10), %xmm6
        movapd  %xmm6, %xmm9            /* ps */

        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm10           /* qs >= 0 ? */
        jae     .Lstar_left
        comisd  %xmm0, %xmm13           /* SR >= 0 ? */
        jae     .Lstar_right
        jmp     .LcopyFR

.Lstar_left:
        movq    %r10, %rbp
        leaq    0(%rsp), %r14           /* chosen physical flux */
        leaq    80(%rsp), %r15          /* chosen conserved vector */
        movapd  %xmm14, %xmm8           /* S = SL */
        jmp     .Lstar
.Lstar_right:
        movq    %r11, %rbp
        leaq    40(%rsp), %r14
        leaq    120(%rsp), %r15
        movapd  %xmm13, %xmm8           /* S = SR */

.Lstar:
        movapd  %xmm8, %xmm0
        subsd   8(%rbp), %xmm0          /* S - u */
        movapd  %xmm8, %xmm1
        subsd   %xmm10, %xmm1           /* S - qs */
        divsd   %xmm1, %xmm0            /* r */
        movapd  %xmm9, %xmm2
        mulsd   %xmm10, %xmm2           /* ps*qs */
        movsd   32(%rbp), %xmm3
        mulsd   8(%rbp), %xmm3          /* p*u */
        subsd   %xmm3, %xmm2
        divsd   %xmm1, %xmm2            /* (ps*qs - p*u)/(S-qs) */

        movsd   0(%rbp), %xmm4
        mulsd   %xmm0, %xmm4            /* rho*r */

        movapd  %xmm4, %xmm5
        subsd   0(%r15), %xmm5
        mulsd   %xmm8, %xmm5
        addsd   0(%r14), %xmm5
        movsd   %xmm5, 0(%rbx)

        movapd  %xmm4, %xmm5
        mulsd   %xmm10, %xmm5           /* rho*r*qs */
        subsd   8(%r15), %xmm5
        mulsd   %xmm8, %xmm5
        addsd   8(%r14), %xmm5
        movsd   %xmm5, 8(%rbx)

        movsd   16(%r15), %xmm5         /* rho*v */
        mulsd   %xmm0, %xmm5
        subsd   16(%r15), %xmm5
        mulsd   %xmm8, %xmm5
        addsd   16(%r14), %xmm5
        movsd   %xmm5, 16(%rbx)

        movsd   24(%r15), %xmm5         /* rho*w */
        mulsd   %xmm0, %xmm5
        subsd   24(%r15), %xmm5
        mulsd   %xmm8, %xmm5
        addsd   24(%r14), %xmm5
        movsd   %xmm5, 24(%rbx)

        movsd   32(%r15), %xmm5         /* E */
        mulsd   %xmm0, %xmm5
        addsd   %xmm2, %xmm5
        subsd   32(%r15), %xmm5
        mulsd   %xmm8, %xmm5
        addsd   32(%r14), %xmm5
        movsd   %xmm5, 32(%rbx)
        jmp     .Lnext

/* =========================== HLLE ==================================== */
.Lhlle:
        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm14           /* SL > 0 ? */
        ja      .LcopyFL
        comisd  %xmm13, %xmm0           /* 0 > SR  <=>  SR < 0 ? */
        ja      .LcopyFR

        movapd  %xmm13, %xmm7
        subsd   %xmm14, %xmm7           /* SR - SL */
        movapd  %xmm13, %xmm6
        mulsd   %xmm14, %xmm6           /* SR*SL */
        xorl    %ecx, %ecx
.Lhlle_loop:
        movsd   0(%rsp,%rcx,8), %xmm0   /* FL[v] */
        mulsd   %xmm13, %xmm0
        movsd   40(%rsp,%rcx,8), %xmm1  /* FR[v] */
        mulsd   %xmm14, %xmm1
        subsd   %xmm1, %xmm0
        movsd   120(%rsp,%rcx,8), %xmm1 /* UR[v] */
        subsd   80(%rsp,%rcx,8), %xmm1  /* UR-UL */
        mulsd   %xmm6, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm7, %xmm0
        movsd   %xmm0, (%rbx,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jne     .Lhlle_loop
        jmp     .Lnext

/* ---- plain copies --------------------------------------------------- */
.LcopyFL:
        movsd   0(%rsp), %xmm0
        movsd   %xmm0, 0(%rbx)
        movsd   8(%rsp), %xmm0
        movsd   %xmm0, 8(%rbx)
        movsd   16(%rsp), %xmm0
        movsd   %xmm0, 16(%rbx)
        movsd   24(%rsp), %xmm0
        movsd   %xmm0, 24(%rbx)
        movsd   32(%rsp), %xmm0
        movsd   %xmm0, 32(%rbx)
        jmp     .Lnext

.LcopyFR:
        movsd   40(%rsp), %xmm0
        movsd   %xmm0, 0(%rbx)
        movsd   48(%rsp), %xmm0
        movsd   %xmm0, 8(%rbx)
        movsd   56(%rsp), %xmm0
        movsd   %xmm0, 16(%rbx)
        movsd   64(%rsp), %xmm0
        movsd   %xmm0, 24(%rbx)
        movsd   72(%rsp), %xmm0
        movsd   %xmm0, 32(%rbx)
        jmp     .Lnext

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rbx)
        movsd   %xmm0, 8(%rbx)
        movsd   %xmm0, 16(%rbx)
        movsd   %xmm0, 24(%rbx)
        movsd   %xmm0, 32(%rbx)

.Lnext:
        addq    $56, %r10
        addq    $56, %r11
        addq    $40, %rbx
        addq    $8,  %r12
        incq    %rax
        cmpq    %r13, %rax
        jle     .Lloop

        addq    $168, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.Lhalf:
        .quad   0x3FE0000000000000      /* 0.5 */

        .section .note.GNU-stack,"",@progbits
