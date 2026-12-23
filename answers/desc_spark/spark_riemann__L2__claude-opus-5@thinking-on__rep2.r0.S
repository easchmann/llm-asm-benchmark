/* HLLC Riemann solver with HLLE switch -- x86-64, AT&T syntax
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 * xmm0 = tiny, r9 = flux
 *
 * Stack frame (relative to %rsp):
 *    0 rhoL   8 uL   16 vL   24 wL   32 pL   40 EL
 *   48 rhoR  56 uR   64 vR   72 wR   80 pR   88 ER
 *   96 SL   104 SR  112 qstar 120 pstar
 *  128 NL   136 NR  144 DL   152 DR
 *  160 tau  168 (free) 176 (free) 184 gammaL 192 gammaR
 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $256, %rsp

        movsd   %xmm0, 160(%rsp)        /* tau */
        addq    $56, %rsi               /* R state base = qm + 56*(f+1) */
        leaq    1(%rdi), %r10           /* number of faces = n+1 */

/* ======================= face loop ======================= */
.Lface:
/* ---------------- left state (qp of cell f-1) ---------------- */
        movsd   0(%rdx), %xmm1          /* rho */
        movsd   8(%rdx), %xmm2          /* u */
        movsd   16(%rdx), %xmm3         /* v */
        movsd   24(%rdx), %xmm4         /* w */
        movsd   32(%rdx), %xmm5         /* p */
        movsd   40(%rdx), %xmm6         /* gamma */
        movsd   48(%rdx), %xmm7         /* eps */
        movsd   %xmm1, 0(%rsp)
        movsd   %xmm2, 8(%rsp)
        movsd   %xmm3, 16(%rsp)
        movsd   %xmm4, 24(%rsp)
        movsd   %xmm5, 32(%rsp)
        movsd   %xmm6, 184(%rsp)
        movapd  %xmm2, %xmm8
        mulsd   %xmm8, %xmm8
        movapd  %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   .LC_half(%rip), %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm8, 40(%rsp)         /* EL */

/* ---------------- right state (qm of cell f) ---------------- */
        movsd   0(%rsi), %xmm1
        movsd   8(%rsi), %xmm2
        movsd   16(%rsi), %xmm3
        movsd   24(%rsi), %xmm4
        movsd   32(%rsi), %xmm5
        movsd   40(%rsi), %xmm6
        movsd   48(%rsi), %xmm7
        movsd   %xmm1, 48(%rsp)
        movsd   %xmm2, 56(%rsp)
        movsd   %xmm3, 64(%rsp)
        movsd   %xmm4, 72(%rsp)
        movsd   %xmm5, 80(%rsp)
        movsd   %xmm6, 192(%rsp)
        movapd  %xmm2, %xmm8
        mulsd   %xmm8, %xmm8
        movapd  %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   .LC_half(%rip), %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm8, 88(%rsp)         /* ER */

/* ---------------- "tiny" test ---------------- */
        xorpd   %xmm11, %xmm11
        movsd   160(%rsp), %xmm10       /* tau */

        movsd   0(%rsp), %xmm0          /* rhoL */
        comisd  %xmm11, %xmm0
        jbe     1f
        comisd  %xmm10, %xmm0
        jb      .Lzero
1:      movsd   32(%rsp), %xmm0         /* pL */
        comisd  %xmm11, %xmm0
        jbe     2f
        comisd  %xmm10, %xmm0
        jb      .Lzero
2:      movsd   48(%rsp), %xmm0         /* rhoR */
        comisd  %xmm11, %xmm0
        jbe     3f
        comisd  %xmm10, %xmm0
        jb      .Lzero
3:      movsd   80(%rsp), %xmm0         /* pR */
        comisd  %xmm11, %xmm0
        jbe     4f
        comisd  %xmm10, %xmm0
        jb      .Lzero
4:

/* ---------------- sound speeds, wave speeds ---------------- */
        movsd   184(%rsp), %xmm9
        mulsd   32(%rsp), %xmm9
        divsd   0(%rsp), %xmm9
        sqrtsd  %xmm9, %xmm9            /* cL */
        movsd   192(%rsp), %xmm10
        mulsd   80(%rsp), %xmm10
        divsd   48(%rsp), %xmm10
        sqrtsd  %xmm10, %xmm10          /* cR */

        movsd   8(%rsp), %xmm0          /* uL */
        movsd   56(%rsp), %xmm2         /* uR */

        movapd  %xmm0, %xmm4
        subsd   %xmm9, %xmm4            /* uL - cL */
        movapd  %xmm2, %xmm5
        subsd   %xmm10, %xmm5           /* uR - cR */
        minsd   %xmm5, %xmm4            /* SL */
        movsd   %xmm4, 96(%rsp)

        movapd  %xmm0, %xmm6
        addsd   %xmm9, %xmm6            /* uL + cL */
        movapd  %xmm2, %xmm7
        addsd   %xmm10, %xmm7           /* uR + cR */
        maxsd   %xmm7, %xmm6            /* SR */
        movsd   %xmm6, 104(%rsp)

        movapd  %xmm4, %xmm1
        subsd   %xmm0, %xmm1            /* NL = SL - uL */
        movsd   %xmm1, 128(%rsp)
        movapd  %xmm6, %xmm3
        subsd   %xmm2, %xmm3            /* NR = SR - uR */
        movsd   %xmm3, 136(%rsp)

/* ---------------- q*, p*, DL, DR ---------------- */
        movsd   48(%rsp), %xmm8
        mulsd   %xmm3, %xmm8            /* rhoR*NR */
        movsd   0(%rsp), %xmm9
        mulsd   %xmm1, %xmm9            /* rhoL*NL */
        movapd  %xmm8, %xmm10
        subsd   %xmm9, %xmm10           /* denominator */
        mulsd   %xmm2, %xmm8            /* rhoR*NR*uR */
        movapd  %xmm9, %xmm11
        mulsd   %xmm0, %xmm11           /* rhoL*NL*uL */
        subsd   %xmm11, %xmm8
        addsd   32(%rsp), %xmm8         /* + pL */
        subsd   80(%rsp), %xmm8         /* - pR */
        divsd   %xmm10, %xmm8           /* q* */
        movsd   %xmm8, 112(%rsp)

        movapd  %xmm8, %xmm11
        subsd   %xmm0, %xmm11           /* q* - uL */
        mulsd   %xmm9, %xmm11           /* rhoL*NL*(q*-uL) */
        addsd   32(%rsp), %xmm11        /* + pL  -> p* */
        movsd   %xmm11, 120(%rsp)

        movapd  %xmm4, %xmm12
        subsd   %xmm8, %xmm12           /* DL = SL - q* */
        movsd   %xmm12, 144(%rsp)
        movapd  %xmm6, %xmm13
        subsd   %xmm8, %xmm13           /* DR = SR - q* */
        movsd   %xmm13, 152(%rsp)

/* ---------------- branch selection ---------------- */
        xorpd   %xmm15, %xmm15
        testq   %r8, %r8
        je      .Lhllc
        movq    0(%rcx), %rax           /* shock of cell f-1 */
        orq     8(%rcx), %rax           /* shock of cell f   */
        je      .Lhllc

        /* ---- HLLE ---- */
        comisd  %xmm15, %xmm4           /* SL ? 0 */
        ja      .LfluxL
        comisd  %xmm15, %xmm6           /* SR ? 0 */
        jb      .LfluxR
        jmp     .Lhlle

.Lhllc:
        comisd  %xmm15, %xmm4           /* SL ? 0 */
        jae     .LfluxL
        comisd  %xmm15, %xmm8           /* q* ? 0 */
        jae     .LstarL
        comisd  %xmm15, %xmm6           /* SR ? 0 */
        jae     .LstarR
        jmp     .LfluxR

/* ======================= plain flux F_X ======================= */
.LfluxL:
        movq    %rsp, %rax
        jmp     .Lfgen
.LfluxR:
        leaq    48(%rsp), %rax
.Lfgen:
        movsd   0(%rax), %xmm1          /* rho */
        movsd   8(%rax), %xmm2          /* u */
        movsd   32(%rax), %xmm3         /* p */
        movapd  %xmm1, %xmm4
        mulsd   %xmm2, %xmm4            /* rho*u */
        movsd   %xmm4, 0(%r9)
        movapd  %xmm4, %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm3, %xmm5            /* rho*u*u + p */
        movsd   %xmm5, 8(%r9)
        movapd  %xmm4, %xmm5
        mulsd   16(%rax), %xmm5         /* rho*u*v */
        movsd   %xmm5, 16(%r9)
        movapd  %xmm4, %xmm5
        mulsd   24(%rax), %xmm5         /* rho*u*w */
        movsd   %xmm5, 24(%r9)
        movsd   40(%rax), %xmm5         /* E */
        addsd   %xmm3, %xmm5
        mulsd   %xmm2, %xmm5            /* (E+p)*u */
        movsd   %xmm5, 32(%r9)
        jmp     .Lnext

/* ============== F_X + S_X ( U*_X - U_X ) ============== */
.LstarL:
        movq    %rsp, %rax
        movapd  %xmm4, %xmm14           /* S  = SL */
        movsd   128(%rsp), %xmm13       /* N  = NL */
        movsd   144(%rsp), %xmm12       /* D  = DL */
        jmp     .Lsgen
.LstarR:
        leaq    48(%rsp), %rax
        movapd  %xmm6, %xmm14           /* S  = SR */
        movsd   136(%rsp), %xmm13       /* N  = NR */
        movsd   152(%rsp), %xmm12       /* D  = DR */
.Lsgen:
        movsd   0(%rax), %xmm1          /* rho */
        movsd   8(%rax), %xmm2          /* u */
        movsd   32(%rax), %xmm3         /* p */
        movsd   40(%rax), %xmm4         /* E */
        movsd   112(%rsp), %xmm5        /* q* */

        movapd  %xmm1, %xmm6
        mulsd   %xmm13, %xmm6
        divsd   %xmm12, %xmm6           /* m = rho*N/D */
        movapd  %xmm1, %xmm7
        mulsd   %xmm2, %xmm7            /* rho*u */

        /* component 0 */
        movapd  %xmm6, %xmm8
        subsd   %xmm1, %xmm8
        mulsd   %xmm14, %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm8, 0(%r9)

        /* component 1 */
        movapd  %xmm6, %xmm8
        mulsd   %xmm5, %xmm8            /* m*q* */
        subsd   %xmm7, %xmm8
        mulsd   %xmm14, %xmm8
        movapd  %xmm7, %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm3, %xmm9            /* rho*u*u + p */
        addsd   %xmm9, %xmm8
        movsd   %xmm8, 8(%r9)

        /* component 2 */
        movsd   16(%rax), %xmm10        /* v */
        movapd  %xmm1, %xmm8
        mulsd   %xmm10, %xmm8           /* rho*v */
        movapd  %xmm8, %xmm9
        mulsd   %xmm13, %xmm9
        divsd   %xmm12, %xmm9           /* rho*v*N/D */
        subsd   %xmm8, %xmm9
        mulsd   %xmm14, %xmm9
        movapd  %xmm7, %xmm11
        mulsd   %xmm10, %xmm11          /* rho*u*v */
        addsd   %xmm11, %xmm9
        movsd   %xmm9, 16(%r9)

        /* component 3 */
        movsd   24(%rax), %xmm10        /* w */
        movapd  %xmm1, %xmm8
        mulsd   %xmm10, %xmm8           /* rho*w */
        movapd  %xmm8, %xmm9
        mulsd   %xmm13, %xmm9
        divsd   %xmm12, %xmm9           /* rho*w*N/D */
        subsd   %xmm8, %xmm9
        mulsd   %xmm14, %xmm9
        movapd  %xmm7, %xmm11
        mulsd   %xmm10, %xmm11          /* rho*u*w */
        addsd   %xmm11, %xmm9
        movsd   %xmm9, 24(%r9)

        /* component 4 */
        movapd  %xmm4, %xmm8
        mulsd   %xmm13, %xmm8           /* E*N */
        movsd   120(%rsp), %xmm9        /* p* */
        mulsd   %xmm5, %xmm9            /* p* q* */
        addsd   %xmm9, %xmm8
        movapd  %xmm3, %xmm9
        mulsd   %xmm2, %xmm9            /* p*u */
        subsd   %xmm9, %xmm8
        divsd   %xmm12, %xmm8           /* E* */
        subsd   %xmm4, %xmm8
        mulsd   %xmm14, %xmm8
        movapd  %xmm4, %xmm9
        addsd   %xmm3, %xmm9
        mulsd   %xmm2, %xmm9            /* (E+p)*u */
        addsd   %xmm9, %xmm8
        movsd   %xmm8, 32(%r9)
        jmp     .Lnext

/* =============== HLLE intermediate state =============== */
.Lhlle:
        movapd  %xmm4, %xmm14           /* SL */
        movapd  %xmm6, %xmm15           /* SR */
        movapd  %xmm15, %xmm13
        mulsd   %xmm14, %xmm13          /* SR*SL */
        movapd  %xmm15, %xmm12
        subsd   %xmm14, %xmm12          /* SR-SL */

        movsd   0(%rsp), %xmm0          /* rhoL */
        movsd   8(%rsp), %xmm1          /* uL */
        movsd   48(%rsp), %xmm2         /* rhoR */
        movsd   56(%rsp), %xmm3         /* uR */
        movapd  %xmm0, %xmm4
        mulsd   %xmm1, %xmm4            /* mL = rhoL*uL */
        movapd  %xmm2, %xmm5
        mulsd   %xmm3, %xmm5            /* mR = rhoR*uR */

        /* component 0 */
        movapd  %xmm15, %xmm6
        mulsd   %xmm4, %xmm6
        movapd  %xmm14, %xmm7
        mulsd   %xmm5, %xmm7
        subsd   %xmm7, %xmm6
        movapd  %xmm2, %xmm7
        subsd   %xmm0, %xmm7
        mulsd   %xmm13, %xmm7
        addsd   %xmm7, %xmm6
        divsd   %xmm12, %xmm6
        movsd   %xmm6, 0(%r9)

        /* component 1 */
        movapd  %xmm4, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   32(%rsp), %xmm8         /* FL1 */
        movapd  %xmm5, %xmm9
        mulsd   %xmm3, %xmm9
        addsd   80(%rsp), %xmm9         /* FR1 */
        movapd  %xmm15, %xmm6
        mulsd   %xmm8, %xmm6
        movapd  %xmm14, %xmm7
        mulsd   %xmm9, %xmm7
        subsd   %xmm7, %xmm6
        movapd  %xmm5, %xmm7
        subsd   %xmm4, %xmm7
        mulsd   %xmm13, %xmm7
        addsd   %xmm7, %xmm6
        divsd   %xmm12, %xmm6
        movsd   %xmm6, 8(%r9)

        /* component 2 */
        movsd   16(%rsp), %xmm8         /* vL */
        movsd   64(%rsp), %xmm9         /* vR */
        movapd  %xmm4, %xmm10
        mulsd   %xmm8, %xmm10           /* FL2 */
        movapd  %xmm5, %xmm11
        mulsd   %xmm9, %xmm11           /* FR2 */
        movapd  %xmm15, %xmm6
        mulsd   %xmm10, %xmm6
        movapd  %xmm14, %xmm7
        mulsd   %xmm11, %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm2, %xmm9            /* rhoR*vR */
        mulsd   %xmm0, %xmm8            /* rhoL*vL */
        subsd   %xmm8, %xmm9
        mulsd   %xmm13, %xmm9
        addsd   %xmm9, %xmm6
        divsd   %xmm12, %xmm6
        movsd   %xmm6, 16(%r9)

        /* component 3 */
        movsd   24(%rsp), %xmm8         /* wL */
        movsd   72(%rsp), %xmm9         /* wR */
        movapd  %xmm4, %xmm10
        mulsd   %xmm8, %xmm10
        movapd  %xmm5, %xmm11
        mulsd   %xmm9, %xmm11
        movapd  %xmm15, %xmm6
        mulsd   %xmm10, %xmm6
        movapd  %xmm14, %xmm7
        mulsd   %xmm11, %xmm7
        subsd   %xmm7, %xmm6
        mulsd   %xmm2, %xmm9
        mulsd   %xmm0, %xmm8
        subsd   %xmm8, %xmm9
        mulsd   %xmm13, %xmm9
        addsd   %xmm9, %xmm6
        divsd   %xmm12, %xmm6
        movsd   %xmm6, 24(%r9)

        /* component 4 */
        movsd   40(%rsp), %xmm8         /* EL */
        movsd   88(%rsp), %xmm9         /* ER */
        movapd  %xmm8, %xmm10
        addsd   32(%rsp), %xmm10
        mulsd   %xmm1, %xmm10           /* FL4 */
        movapd  %xmm9, %xmm11
        addsd   80(%rsp), %xmm11
        mulsd   %xmm3, %xmm11           /* FR4 */
        movapd  %xmm15, %xmm6
        mulsd   %xmm10, %xmm6
        movapd  %xmm14, %xmm7
        mulsd   %xmm11, %xmm7
        subsd   %xmm7, %xmm6
        movapd  %xmm9, %xmm7
        subsd   %xmm8, %xmm7
        mulsd   %xmm13, %xmm7
        addsd   %xmm7, %xmm6
        divsd   %xmm12, %xmm6
        movsd   %xmm6, 32(%r9)
        jmp     .Lnext

/* ======================= zero flux ======================= */
.Lzero:
        xorpd   %xmm0, %xmm0
        movupd  %xmm0, 0(%r9)
        movupd  %xmm0, 16(%r9)
        movsd   %xmm0, 32(%r9)

/* ======================= loop tail ======================= */
.Lnext:
        addq    $56, %rdx
        addq    $56, %rsi
        addq    $8, %rcx
        addq    $40, %r9
        decq    %r10
        jne     .Lface

        movq    %rbp, %rsp
        popq    %rbp
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.LC_half:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
