/*
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny, double *flux);
 *
 * HLLC/HLLE approximate Riemann solver.
 * GNU assembler, AT&T syntax, System V AMD64, SSE2 only.
 *
 * Arguments: rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux
 */

        .section .rodata
        .align 8
.LC0:                            /* 0.5 */
        .double 0.5
.LC1:                            /* 1.0 */
        .double 1.0

        .text
        .p2align 4
        .globl spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        movq    %rdi, %r10              /* face count = n + 1              */
        incq    %r10
        movq    %rdx, %r11              /* r11 = qp                        */
        leaq    56(%rsi), %rdx          /* rdx -> right state (qm + 7)     */
        movq    %r11, %rsi              /* rsi -> left state  (qp)         */
        subq    $208, %rsp
        movsd   %xmm0, 200(%rsp)        /* save tiny                       */

/*
 * Scratch stack layout (per iteration):
 *   0-39   FL[5]      40-79   FR[5]
 *   80-119 UL[5]      120-159 UR[5]
 *   160 qs    168 ps    176 r    184 (r-1)    192 (S-qs)    200 tiny
 */
.Lloop:
        /* ---- left state = right face of cell f-1, from qp ---- */
        movsd   0(%rsi), %xmm0          /* rhoL */
        movsd   8(%rsi), %xmm1          /* uL   */
        movsd   16(%rsi), %xmm2         /* vL   */
        movsd   24(%rsi), %xmm3         /* wL   */
        movsd   32(%rsi), %xmm4         /* pL   */
        /* ---- right state = left face of cell f, from qm ---- */
        movsd   0(%rdx), %xmm8          /* rhoR */
        movsd   8(%rdx), %xmm9          /* uR   */
        movsd   16(%rdx), %xmm10        /* vR   */
        movsd   24(%rdx), %xmm11        /* wR   */
        movsd   32(%rdx), %xmm12        /* pR   */

        /* zero flux if any of rhoL,pL,rhoR,pR lies in (0, tiny) */
        movsd   200(%rsp), %xmm15
        comisd  %xmm15, %xmm0
        jb      .Lzero
        comisd  %xmm15, %xmm4
        jb      .Lzero
        comisd  %xmm15, %xmm8
        jb      .Lzero
        comisd  %xmm15, %xmm12
        jb      .Lzero

        /* ---- total energies ---- */
        movsd   %xmm1, %xmm14
        mulsd   %xmm1, %xmm14           /* uL^2 */
        movsd   %xmm2, %xmm15
        mulsd   %xmm2, %xmm15           /* vL^2 */
        addsd   %xmm15, %xmm14
        movsd   %xmm3, %xmm15
        mulsd   %xmm3, %xmm15           /* wL^2 */
        addsd   %xmm15, %xmm14
        mulsd   %xmm0, %xmm14           /* * rhoL */
        mulsd   .LC0(%rip), %xmm14      /* * 0.5 */
        addsd   48(%rsi), %xmm14        /* + internal energy */
        movsd   %xmm14, %xmm5           /* EL */

        movsd   %xmm9, %xmm14
        mulsd   %xmm9, %xmm14
        movsd   %xmm10, %xmm15
        mulsd   %xmm10, %xmm15
        addsd   %xmm15, %xmm14
        movsd   %xmm11, %xmm15
        mulsd   %xmm11, %xmm15
        addsd   %xmm15, %xmm14
        mulsd   %xmm8, %xmm14
        mulsd   .LC0(%rip), %xmm14
        addsd   48(%rdx), %xmm14
        movsd   %xmm14, %xmm13          /* ER */

        /* ---- Davis wave speeds ---- */
        movsd   40(%rsi), %xmm14        /* gammaL */
        mulsd   %xmm4, %xmm14           /* gammaL*pL */
        divsd   %xmm0, %xmm14           /* / rhoL */
        sqrtsd  %xmm14, %xmm14          /* cL */
        movsd   %xmm1, %xmm6
        subsd   %xmm14, %xmm6           /* uL - cL */
        movsd   %xmm1, %xmm7
        addsd   %xmm14, %xmm7           /* uL + cL */

        movsd   40(%rdx), %xmm14        /* gammaR */
        mulsd   %xmm12, %xmm14
        divsd   %xmm8, %xmm14
        sqrtsd  %xmm14, %xmm14          /* cR */
        movsd   %xmm9, %xmm15
        subsd   %xmm14, %xmm15          /* uR - cR */
        minsd   %xmm15, %xmm6           /* SL */
        movsd   %xmm9, %xmm15
        addsd   %xmm14, %xmm15          /* uR + cR */
        maxsd   %xmm15, %xmm7           /* SR */

        /* ---- conserved vectors UL, UR and physical fluxes FL, FR ---- */
        movsd   %xmm0, 80(%rsp)         /* UL0 = rhoL */
        movsd   %xmm0, %xmm14
        mulsd   %xmm1, %xmm14           /* rhoL*uL */
        movsd   %xmm14, 88(%rsp)        /* UL1 */
        movsd   %xmm0, %xmm15
        mulsd   %xmm2, %xmm15           /* rhoL*vL */
        movsd   %xmm15, 96(%rsp)        /* UL2 */
        mulsd   %xmm1, %xmm15
        movsd   %xmm15, 16(%rsp)        /* FL2 */
        movsd   %xmm0, %xmm15
        mulsd   %xmm3, %xmm15           /* rhoL*wL */
        movsd   %xmm15, 104(%rsp)       /* UL3 */
        mulsd   %xmm1, %xmm15
        movsd   %xmm15, 24(%rsp)        /* FL3 */
        movsd   %xmm5, 112(%rsp)        /* UL4 = EL */
        movsd   %xmm14, 0(%rsp)         /* FL0 = rhoL*uL */
        movsd   %xmm14, %xmm15
        mulsd   %xmm1, %xmm15           /* rhoL*uL^2 */
        addsd   %xmm4, %xmm15
        movsd   %xmm15, 8(%rsp)         /* FL1 */
        movsd   %xmm5, %xmm15
        addsd   %xmm4, %xmm15           /* EL+pL */
        mulsd   %xmm1, %xmm15
        movsd   %xmm15, 32(%rsp)        /* FL4 */

        movsd   %xmm8, 120(%rsp)        /* UR0 = rhoR */
        movsd   %xmm8, %xmm14
        mulsd   %xmm9, %xmm14           /* rhoR*uR */
        movsd   %xmm14, 128(%rsp)       /* UR1 */
        movsd   %xmm8, %xmm15
        mulsd   %xmm10, %xmm15          /* rhoR*vR */
        movsd   %xmm15, 136(%rsp)       /* UR2 */
        mulsd   %xmm9, %xmm15
        movsd   %xmm15, 56(%rsp)        /* FR2 */
        movsd   %xmm8, %xmm15
        mulsd   %xmm11, %xmm15          /* rhoR*wR */
        movsd   %xmm15, 144(%rsp)       /* UR3 */
        mulsd   %xmm9, %xmm15
        movsd   %xmm15, 64(%rsp)        /* FR3 */
        movsd   %xmm13, 152(%rsp)       /* UR4 = ER */
        movsd   %xmm14, 40(%rsp)        /* FR0 = rhoR*uR */
        movsd   %xmm14, %xmm15
        mulsd   %xmm9, %xmm15           /* rhoR*uR^2 */
        addsd   %xmm12, %xmm15
        movsd   %xmm15, 48(%rsp)        /* FR1 */
        movsd   %xmm13, %xmm15
        addsd   %xmm12, %xmm15          /* ER+pR */
        mulsd   %xmm9, %xmm15
        movsd   %xmm15, 72(%rsp)        /* FR4 */

        /* ---- HLLC or HLLE? ---- */
        testq   %r8, %r8
        jz      .Lhllc
        movq    0(%rcx), %rax           /* shock flag, cell f-1 */
        orq     8(%rcx), %rax           /* shock flag, cell f   */
        jz      .Lhllc

        /* ================= HLLE ================= */
        pxor    %xmm15, %xmm15
        comisd  %xmm15, %xmm6
        ja      .LfluxL                 /* SL > 0 -> left flux */
        comisd  %xmm15, %xmm7
        jb      .LfluxR                 /* SR < 0 -> right flux */

        /* flux = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
        movsd   %xmm7, %xmm14
        mulsd   0(%rsp), %xmm14         /* SR*FL0 */
        movsd   %xmm6, %xmm15
        mulsd   40(%rsp), %xmm15        /* SL*FR0 */
        subsd   %xmm15, %xmm14
        movsd   120(%rsp), %xmm15
        subsd   80(%rsp), %xmm15        /* UR0-UL0 */
        mulsd   %xmm7, %xmm15
        mulsd   %xmm6, %xmm15
        addsd   %xmm15, %xmm14
        movsd   %xmm7, %xmm15
        subsd   %xmm6, %xmm15           /* SR-SL */
        divsd   %xmm15, %xmm14
        movsd   %xmm14, 0(%r9)

        movsd   %xmm7, %xmm14
        mulsd   8(%rsp), %xmm14
        movsd   %xmm6, %xmm15
        mulsd   48(%rsp), %xmm15
        subsd   %xmm15, %xmm14
        movsd   128(%rsp), %xmm15
        subsd   88(%rsp), %xmm15
        mulsd   %xmm7, %xmm15
        mulsd   %xmm6, %xmm15
        addsd   %xmm15, %xmm14
        movsd   %xmm7, %xmm15
        subsd   %xmm6, %xmm15
        divsd   %xmm15, %xmm14
        movsd   %xmm14, 8(%r9)

        movsd   %xmm7, %xmm14
        mulsd   16(%rsp), %xmm14
        movsd   %xmm6, %xmm15
        mulsd   56(%rsp), %xmm15
        subsd   %xmm15, %xmm14
        movsd   136(%rsp), %xmm15
        subsd   96(%rsp), %xmm15
        mulsd   %xmm7, %xmm15
        mulsd   %xmm6, %xmm15
        addsd   %xmm15, %xmm14
        movsd   %xmm7, %xmm15
        subsd   %xmm6, %xmm15
        divsd   %xmm15, %xmm14
        movsd   %xmm14, 16(%r9)

        movsd   %xmm7, %xmm14
        mulsd   24(%rsp), %xmm14
        movsd   %xmm6, %xmm15
        mulsd   64(%rsp), %xmm15
        subsd   %xmm15, %xmm14
        movsd   144(%rsp), %xmm15
        subsd   104(%rsp), %xmm15
        mulsd   %xmm7, %xmm15
        mulsd   %xmm6, %xmm15
        addsd   %xmm15, %xmm14
        movsd   %xmm7, %xmm15
        subsd   %xmm6, %xmm15
        divsd   %xmm15, %xmm14
        movsd   %xmm14, 24(%r9)

        movsd   %xmm7, %xmm14
        mulsd   32(%rsp), %xmm14
        movsd   %xmm6, %xmm15
        mulsd   72(%rsp), %xmm15
        subsd   %xmm15, %xmm14
        movsd   152(%rsp), %xmm15
        subsd   112(%rsp), %xmm15
        mulsd   %xmm7, %xmm15
        mulsd   %xmm6, %xmm15
        addsd   %xmm15, %xmm14
        movsd   %xmm7, %xmm15
        subsd   %xmm6, %xmm15
        divsd   %xmm15, %xmm14
        movsd   %xmm14, 32(%r9)
        jmp     .Lnext

        /* ================= HLLC ================= */
.Lhllc:
        pxor    %xmm15, %xmm15
        comisd  %xmm15, %xmm6
        jae     .LfluxL                 /* SL >= 0 -> left flux */

        /* contact speed qs and contact pressure ps */
        movsd   %xmm7, %xmm14
        subsd   %xmm9, %xmm14           /* SR-uR */
        mulsd   %xmm8, %xmm14           /* dR = rhoR*(SR-uR) */
        movsd   %xmm14, 160(%rsp)
        movsd   %xmm6, %xmm14
        subsd   %xmm1, %xmm14           /* SL-uL */
        mulsd   %xmm0, %xmm14           /* dL = rhoL*(SL-uL) */
        movsd   %xmm14, 168(%rsp)

        movsd   160(%rsp), %xmm14
        mulsd   %xmm9, %xmm14           /* dR*uR */
        movsd   168(%rsp), %xmm15
        mulsd   %xmm1, %xmm15           /* dL*uL */
        subsd   %xmm15, %xmm14
        addsd   %xmm4, %xmm14           /* + pL */
        subsd   %xmm12, %xmm14          /* - pR */
        movsd   160(%rsp), %xmm15
        subsd   168(%rsp), %xmm15       /* dR - dL */
        divsd   %xmm15, %xmm14          /* qs */

        movsd   %xmm14, %xmm15
        subsd   %xmm1, %xmm15           /* qs - uL */
        mulsd   168(%rsp), %xmm15       /* dL*(qs-uL) */
        addsd   %xmm4, %xmm15           /* ps */
        movsd   %xmm14, 160(%rsp)       /* qs */
        movsd   %xmm15, 168(%rsp)       /* ps */

        pxor    %xmm2, %xmm2            /* zero (vL no longer needed) */
        comisd  %xmm2, %xmm14
        jae     .LhstarL                /* qs >= 0 -> left star  */
        comisd  %xmm2, %xmm7
        jae     .LhstarR                /* SR >= 0 -> right star */
        jmp     .LfluxR                 /* SR < 0 -> right flux  */

        /* ---------- star region, left side, S = SL ---------- */
.LhstarL:
        movsd   %xmm6, %xmm14
        subsd   %xmm1, %xmm14           /* S - uL */
        movsd   %xmm6, %xmm15
        subsd   160(%rsp), %xmm15       /* S - qs */
        divsd   %xmm15, %xmm14          /* r */
        movsd   %xmm14, 176(%rsp)       /* r */
        movsd   %xmm15, 192(%rsp)       /* S - qs */
        subsd   .LC1(%rip), %xmm14      /* r - 1 */
        movsd   %xmm14, 184(%rsp)       /* B */

        movsd   %xmm0, %xmm14           /* rhoL */
        mulsd   184(%rsp), %xmm14       /* rhoL*B */
        mulsd   %xmm6, %xmm14
        addsd   0(%rsp), %xmm14         /* + FL0 */
        movsd   %xmm14, 0(%r9)

        movsd   176(%rsp), %xmm14       /* r */
        mulsd   160(%rsp), %xmm14       /* r*qs */
        mulsd   %xmm0, %xmm14           /* *rhoL */
        subsd   88(%rsp), %xmm14        /* - UL1 */
        mulsd   %xmm6, %xmm14
        addsd   8(%rsp), %xmm14         /* + FL1 */
        movsd   %xmm14, 8(%r9)

        movsd   96(%rsp), %xmm14        /* UL2 */
        mulsd   184(%rsp), %xmm14
        mulsd   %xmm6, %xmm14
        addsd   16(%rsp), %xmm14        /* + FL2 */
        movsd   %xmm14, 16(%r9)

        movsd   104(%rsp), %xmm14       /* UL3 */
        mulsd   184(%rsp), %xmm14
        mulsd   %xmm6, %xmm14
        addsd   24(%rsp), %xmm14        /* + FL3 */
        movsd   %xmm14, 24(%r9)

        movsd   168(%rsp), %xmm14       /* ps */
        mulsd   160(%rsp), %xmm14       /* ps*qs */
        movsd   %xmm4, %xmm15
        mulsd   %xmm1, %xmm15           /* pL*uL */
        subsd   %xmm15, %xmm14
        divsd   192(%rsp), %xmm14       /* /(S-qs) */
        movsd   %xmm5, %xmm15
        mulsd   184(%rsp), %xmm15       /* EL*B */
        addsd   %xmm15, %xmm14
        mulsd   %xmm6, %xmm14
        addsd   32(%rsp), %xmm14        /* + FL4 */
        movsd   %xmm14, 32(%r9)
        jmp     .Lnext

        /* ---------- star region, right side, S = SR ---------- */
.LhstarR:
        movsd   %xmm7, %xmm14
        subsd   %xmm9, %xmm14           /* S - uR */
        movsd   %xmm7, %xmm15
        subsd   160(%rsp), %xmm15       /* S - qs */
        divsd   %xmm15, %xmm14          /* r */
        movsd   %xmm14, 176(%rsp)
        movsd   %xmm15, 192(%rsp)
        subsd   .LC1(%rip), %xmm14
        movsd   %xmm14, 184(%rsp)       /* B = r - 1 */

        movsd   %xmm8, %xmm14           /* rhoR */
        mulsd   184(%rsp), %xmm14
        mulsd   %xmm7, %xmm14
        addsd   40(%rsp), %xmm14        /* + FR0 */
        movsd   %xmm14, 0(%r9)

        movsd   176(%rsp), %xmm14
        mulsd   160(%rsp), %xmm14
        mulsd   %xmm8, %xmm14
        subsd   128(%rsp), %xmm14       /* - UR1 */
        mulsd   %xmm7, %xmm14
        addsd   48(%rsp), %xmm14        /* + FR1 */
        movsd   %xmm14, 8(%r9)

        movsd   136(%rsp), %xmm14       /* UR2 */
        mulsd   184(%rsp), %xmm14
        mulsd   %xmm7, %xmm14
        addsd   56(%rsp), %xmm14        /* + FR2 */
        movsd   %xmm14, 16(%r9)

        movsd   144(%rsp), %xmm14       /* UR3 */
        mulsd   184(%rsp), %xmm14
        mulsd   %xmm7, %xmm14
        addsd   64(%rsp), %xmm14        /* + FR3 */
        movsd   %xmm14, 24(%r9)

        movsd   168(%rsp), %xmm14       /* ps */
        mulsd   160(%rsp), %xmm14       /* ps*qs */
        movsd   %xmm12, %xmm15
        mulsd   %xmm9, %xmm15           /* pR*uR */
        subsd   %xmm15, %xmm14
        divsd   192(%rsp), %xmm14
        movsd   %xmm13, %xmm15          /* ER */
        mulsd   184(%rsp), %xmm15       /* ER*B */
        addsd   %xmm15, %xmm14
        mulsd   %xmm7, %xmm14
        addsd   72(%rsp), %xmm14        /* + FR4 */
        movsd   %xmm14, 32(%r9)
        jmp     .Lnext

        /* ---------- plain flux copies ---------- */
.LfluxL:
        movups  0(%rsp), %xmm14
        movups  %xmm14, 0(%r9)
        movups  16(%rsp), %xmm14
        movups  %xmm14, 16(%r9)
        movsd   32(%rsp), %xmm14
        movsd   %xmm14, 32(%r9)
        jmp     .Lnext

.LfluxR:
        movups  40(%rsp), %xmm14
        movups  %xmm14, 0(%r9)
        movups  56(%rsp), %xmm14
        movups  %xmm14, 16(%r9)
        movsd   72(%rsp), %xmm14
        movsd   %xmm14, 32(%r9)
        jmp     .Lnext

.Lzero:
        pxor    %xmm14, %xmm14
        movups  %xmm14, 0(%r9)
        movups  %xmm14, 16(%r9)
        movsd   %xmm14, 32(%r9)
        /* fall through */

.Lnext:
        addq    $56, %rsi
        addq    $56, %rdx
        addq    $8, %rcx
        addq    $40, %r9
        decq    %r10
        jnz     .Lloop

        addq    $208, %rsp
        ret
        .size   spark_riemann, . - spark_riemann

        .section .note.GNU-stack,"",@progbits
