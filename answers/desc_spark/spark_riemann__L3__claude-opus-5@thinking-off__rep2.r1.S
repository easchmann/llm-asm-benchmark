    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * Scalar SSE2 implementation, one face per loop iteration.
 */

/* ---------- stack slot offsets (relative to %rbp) ---------- */
    .set OTINY,  -8
    .set ORHOL, -16
    .set OUL,   -24
    .set OVL,   -32
    .set OWL,   -40
    .set OPL,   -48
    .set OEL,   -56
    .set ORHOR, -64
    .set OUR,   -72
    .set OVR,   -80
    .set OWR,   -88
    .set OPR,   -96
    .set OER,  -104
    .set OSL,  -112
    .set OSR,  -120
    .set OFL,  -160        /* 5 doubles, ascending */
    .set OFR,  -200        /* 5 doubles, ascending */
    .set OQS,  -208
    .set OPS,  -216
    .set ON,   -224
    .set OSIDE,-272        /* rho,u,v,w,p,E of selected side */

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $352, %rsp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movsd   %xmm0, OTINY(%rbp)
    movq    %rdi, ON(%rbp)
    movq    %rsi, %r12                  /* qm     */
    movq    %rdx, %r13                  /* qp     */
    movq    %rcx, %r14                  /* shock  */
    movq    %r9,  %r15                  /* flux   */
    movq    %r8,  %rbx                  /* hybrid */

    xorq    %r10, %r10                  /* f = 0 */

.Lloop:
    movq    %r10, %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r11           /* &qp[7*f]     : cell f-1 */
    leaq    56(%r12,%rax), %rdi         /* &qm[7*(f+1)] : cell f   */

    /* ---------------- left state ---------------- */
    movsd    0(%r11), %xmm1             /* rhoL */
    movsd    8(%r11), %xmm2             /* uL   */
    movsd   16(%r11), %xmm3             /* vL   */
    movsd   24(%r11), %xmm4             /* wL   */
    movsd   32(%r11), %xmm5             /* pL   */
    movsd   %xmm1, ORHOL(%rbp)
    movsd   %xmm2, OUL(%rbp)
    movsd   %xmm3, OVL(%rbp)
    movsd   %xmm4, OWL(%rbp)
    movsd   %xmm5, OPL(%rbp)

    /* ---------------- right state ---------------- */
    movsd    0(%rdi), %xmm6             /* rhoR */
    movsd    8(%rdi), %xmm7             /* uR   */
    movsd   16(%rdi), %xmm8             /* vR   */
    movsd   24(%rdi), %xmm9             /* wR   */
    movsd   32(%rdi), %xmm10            /* pR   */
    movsd   %xmm6,  ORHOR(%rbp)
    movsd   %xmm7,  OUR(%rbp)
    movsd   %xmm8,  OVR(%rbp)
    movsd   %xmm9,  OWR(%rbp)
    movsd   %xmm10, OPR(%rbp)

    /* ------- if min(rhoL,rhoR,pL,pR) < tiny -> zero flux ------- */
    movapd  %xmm1,  %xmm11
    minsd   %xmm6,  %xmm11
    minsd   %xmm5,  %xmm11
    minsd   %xmm10, %xmm11
    movsd   OTINY(%rbp), %xmm0
    ucomisd %xmm11, %xmm0               /* tiny > min ? */
    ja      .Lzero

    /* ---------------- sound speeds ---------------- */
    movsd   40(%r11), %xmm12            /* gammaL */
    mulsd   %xmm5,  %xmm12
    divsd   %xmm1,  %xmm12
    sqrtsd  %xmm12, %xmm12              /* cL */
    movsd   40(%rdi), %xmm13            /* gammaR */
    mulsd   %xmm10, %xmm13
    divsd   %xmm6,  %xmm13
    sqrtsd  %xmm13, %xmm13              /* cR */

    /* ---------------- total energies ---------------- */
    movapd  %xmm2,  %xmm14
    mulsd   %xmm14, %xmm14
    movapd  %xmm3,  %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm4,  %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm1,  %xmm14
    mulsd   .LChalf(%rip), %xmm14
    addsd   48(%r11), %xmm14
    movsd   %xmm14, OEL(%rbp)           /* EL */

    movapd  %xmm7,  %xmm14
    mulsd   %xmm14, %xmm14
    movapd  %xmm8,  %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm9,  %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm6,  %xmm14
    mulsd   .LChalf(%rip), %xmm14
    addsd   48(%rdi), %xmm14
    movsd   %xmm14, OER(%rbp)           /* ER */

    /* ---------------- Davis wave speeds ---------------- */
    movapd  %xmm2,  %xmm14
    subsd   %xmm12, %xmm14              /* uL-cL */
    movapd  %xmm7,  %xmm15
    subsd   %xmm13, %xmm15              /* uR-cR */
    minsd   %xmm15, %xmm14
    movsd   %xmm14, OSL(%rbp)
    movapd  %xmm2,  %xmm14
    addsd   %xmm12, %xmm14              /* uL+cL */
    movapd  %xmm7,  %xmm15
    addsd   %xmm13, %xmm15              /* uR+cR */
    maxsd   %xmm15, %xmm14
    movsd   %xmm14, OSR(%rbp)

    /* ---------------- left physical flux ---------------- */
    movapd  %xmm1,  %xmm12
    mulsd   %xmm2,  %xmm12              /* rhoL*uL */
    movsd   %xmm12, OFL+0(%rbp)
    movapd  %xmm12, %xmm14
    mulsd   %xmm2,  %xmm14
    addsd   %xmm5,  %xmm14
    movsd   %xmm14, OFL+8(%rbp)
    movapd  %xmm12, %xmm14
    mulsd   %xmm3,  %xmm14
    movsd   %xmm14, OFL+16(%rbp)
    movapd  %xmm12, %xmm14
    mulsd   %xmm4,  %xmm14
    movsd   %xmm14, OFL+24(%rbp)
    movsd   OEL(%rbp), %xmm14
    addsd   %xmm5,  %xmm14
    mulsd   %xmm2,  %xmm14
    movsd   %xmm14, OFL+32(%rbp)

    /* ---------------- right physical flux ---------------- */
    movapd  %xmm6,  %xmm12
    mulsd   %xmm7,  %xmm12              /* rhoR*uR */
    movsd   %xmm12, OFR+0(%rbp)
    movapd  %xmm12, %xmm14
    mulsd   %xmm7,  %xmm14
    addsd   %xmm10, %xmm14
    movsd   %xmm14, OFR+8(%rbp)
    movapd  %xmm12, %xmm14
    mulsd   %xmm8,  %xmm14
    movsd   %xmm14, OFR+16(%rbp)
    movapd  %xmm12, %xmm14
    mulsd   %xmm9,  %xmm14
    movsd   %xmm14, OFR+24(%rbp)
    movsd   OER(%rbp), %xmm14
    addsd   %xmm10, %xmm14
    mulsd   %xmm7,  %xmm14
    movsd   %xmm14, OFR+32(%rbp)

    /* ---------------- scheme selection ---------------- */
    testq   %rbx, %rbx
    je      .Lhllc
    movq     (%r14,%r10,8), %rax        /* shock[f]   -> cell f-1 */
    orq     8(%r14,%r10,8), %rax        /* shock[f+1] -> cell f   */
    jne     .Lhlle

/* =========================== HLLC =========================== */
.Lhllc:
    pxor    %xmm0, %xmm0
    movsd   OSL(%rbp), %xmm1
    ucomisd %xmm0,  %xmm1
    jae     .Lout_left                  /* SL >= 0 */

    /* contact speed qs */
    movsd   ORHOR(%rbp), %xmm1
    movsd   OSR(%rbp),   %xmm2
    subsd   OUR(%rbp),   %xmm2          /* SR-uR */
    mulsd   %xmm2,  %xmm1               /* aR = rhoR*(SR-uR) */
    movapd  %xmm1,  %xmm4
    mulsd   OUR(%rbp),   %xmm4          /* aR*uR */

    movsd   ORHOL(%rbp), %xmm5
    movsd   OSL(%rbp),   %xmm6
    subsd   OUL(%rbp),   %xmm6          /* SL-uL */
    mulsd   %xmm6,  %xmm5               /* aL = rhoL*(SL-uL) */
    movapd  %xmm5,  %xmm8
    mulsd   OUL(%rbp),   %xmm8          /* aL*uL */

    subsd   %xmm8,  %xmm4
    addsd   OPL(%rbp),   %xmm4
    subsd   OPR(%rbp),   %xmm4          /* numerator */
    movapd  %xmm1,  %xmm9
    subsd   %xmm5,  %xmm9               /* aR - aL */
    divsd   %xmm9,  %xmm4               /* qs */
    movsd   %xmm4,  OQS(%rbp)

    movapd  %xmm4,  %xmm10
    subsd   OUL(%rbp),  %xmm10
    mulsd   %xmm5,  %xmm10
    addsd   OPL(%rbp),  %xmm10          /* ps */
    movsd   %xmm10, OPS(%rbp)

    pxor    %xmm0, %xmm0
    ucomisd %xmm0, %xmm4
    jb      .Lhllc_rside                /* qs < 0 */

    /* ----- left side, S = SL ----- */
    movsd   OSL(%rbp),   %xmm0
    movsd   ORHOL(%rbp), %xmm1
    movsd   %xmm1,  OSIDE+0(%rbp)
    movsd   OUL(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+8(%rbp)
    movsd   OVL(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+16(%rbp)
    movsd   OWL(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+24(%rbp)
    movsd   OPL(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+32(%rbp)
    movsd   OEL(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+40(%rbp)
    leaq    OFL(%rbp), %rdi
    jmp     .Lstar

.Lhllc_rside:
    movsd   OSR(%rbp), %xmm0
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lout_right                 /* SR < 0 */

    /* ----- right side, S = SR ----- */
    movsd   ORHOR(%rbp), %xmm1
    movsd   %xmm1,  OSIDE+0(%rbp)
    movsd   OUR(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+8(%rbp)
    movsd   OVR(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+16(%rbp)
    movsd   OWR(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+24(%rbp)
    movsd   OPR(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+32(%rbp)
    movsd   OER(%rbp),   %xmm1
    movsd   %xmm1,  OSIDE+40(%rbp)
    leaq    OFR(%rbp), %rdi

.Lstar:
    /* xmm0 = S ; rdi -> chosen physical flux ; OSIDE = rho,u,v,w,p,E */
    leaq    OSIDE(%rbp), %r11
    movsd    0(%r11), %xmm1             /* rho */
    movsd    8(%r11), %xmm2             /* u   */
    movsd   16(%r11), %xmm3             /* v   */
    movsd   24(%r11), %xmm4             /* w   */
    movsd   32(%r11), %xmm5             /* p   */
    movsd   40(%r11), %xmm6             /* E   */

    movsd   OQS(%rbp), %xmm7            /* qs */
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8                /* S - qs */
    movapd  %xmm0, %xmm9
    subsd   %xmm2, %xmm9
    divsd   %xmm8, %xmm9                /* r = (S-u)/(S-qs) */

    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax         /* &flux[5*f] */

    /* mass */
    movapd  %xmm1,  %xmm10
    mulsd   %xmm9,  %xmm10              /* rho*r */
    movapd  %xmm10, %xmm11
    subsd   %xmm1,  %xmm11
    mulsd   %xmm0,  %xmm11
    addsd    0(%rdi), %xmm11
    movsd   %xmm11,  0(%rax)

    /* x-momentum */
    movapd  %xmm10, %xmm11
    mulsd   %xmm7,  %xmm11              /* rho*r*qs */
    movapd  %xmm1,  %xmm12
    mulsd   %xmm2,  %xmm12              /* rho*u */
    subsd   %xmm12, %xmm11
    mulsd   %xmm0,  %xmm11
    addsd    8(%rdi), %xmm11
    movsd   %xmm11,  8(%rax)

    /* y-momentum */
    movapd  %xmm1,  %xmm12
    mulsd   %xmm3,  %xmm12              /* rho*v */
    movapd  %xmm12, %xmm11
    mulsd   %xmm9,  %xmm11              /* rho*v*r */
    subsd   %xmm12, %xmm11
    mulsd   %xmm0,  %xmm11
    addsd   16(%rdi), %xmm11
    movsd   %xmm11, 16(%rax)

    /* z-momentum */
    movapd  %xmm1,  %xmm12
    mulsd   %xmm4,  %xmm12              /* rho*w */
    movapd  %xmm12, %xmm11
    mulsd   %xmm9,  %xmm11
    subsd   %xmm12, %xmm11
    mulsd   %xmm0,  %xmm11
    addsd   24(%rdi), %xmm11
    movsd   %xmm11, 24(%rax)

    /* energy */
    movapd  %xmm6,  %xmm11
    mulsd   %xmm9,  %xmm11              /* E*r */
    movsd   OPS(%rbp), %xmm12
    mulsd   %xmm7,  %xmm12              /* ps*qs */
    movapd  %xmm5,  %xmm13
    mulsd   %xmm2,  %xmm13              /* p*u */
    subsd   %xmm13, %xmm12
    divsd   %xmm8,  %xmm12              /* /(S-qs) */
    addsd   %xmm12, %xmm11              /* star4 */
    subsd   %xmm6,  %xmm11              /* - E */
    mulsd   %xmm0,  %xmm11
    addsd   32(%rdi), %xmm11
    movsd   %xmm11, 32(%rax)
    jmp     .Lnext

/* =========================== HLLE =========================== */
.Lhlle:
    pxor    %xmm0, %xmm0
    movsd   OSL(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    ja      .Lout_left                  /* SL > 0 */
    movsd   OSR(%rbp), %xmm2
    ucomisd %xmm0, %xmm2
    jb      .Lout_right                 /* SR < 0 */

    movapd  %xmm1, %xmm3                /* SL */
    movapd  %xmm2, %xmm4                /* SR */
    movapd  %xmm4, %xmm5
    subsd   %xmm3, %xmm5                /* SR-SL */
    movapd  %xmm4, %xmm6
    mulsd   %xmm3, %xmm6                /* SR*SL */

    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax         /* &flux[5*f] */

    movsd   ORHOL(%rbp), %xmm10
    movsd   ORHOR(%rbp), %xmm11

    /* mass */
    movapd  %xmm11, %xmm7
    subsd   %xmm10, %xmm7
    mulsd   %xmm6,  %xmm7
    movsd   OFL+0(%rbp), %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   OFR+0(%rbp), %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7,  0(%rax)

    /* x-momentum */
    movapd  %xmm11, %xmm7
    mulsd   OUR(%rbp), %xmm7
    movapd  %xmm10, %xmm8
    mulsd   OUL(%rbp), %xmm8
    subsd   %xmm8,  %xmm7
    mulsd   %xmm6,  %xmm7
    movsd   OFL+8(%rbp), %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   OFR+8(%rbp), %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7,  8(%rax)

    /* y-momentum */
    movapd  %xmm11, %xmm7
    mulsd   OVR(%rbp), %xmm7
    movapd  %xmm10, %xmm8
    mulsd   OVL(%rbp), %xmm8
    subsd   %xmm8,  %xmm7
    mulsd   %xmm6,  %xmm7
    movsd   OFL+16(%rbp), %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   OFR+16(%rbp), %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7, 16(%rax)

    /* z-momentum */
    movapd  %xmm11, %xmm7
    mulsd   OWR(%rbp), %xmm7
    movapd  %xmm10, %xmm8
    mulsd   OWL(%rbp), %xmm8
    subsd   %xmm8,  %xmm7
    mulsd   %xmm6,  %xmm7
    movsd   OFL+24(%rbp), %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   OFR+24(%rbp), %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7, 24(%rax)

    /* energy */
    movsd   OER(%rbp), %xmm7
    subsd   OEL(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   OFL+32(%rbp), %xmm8
    mulsd   %xmm4,  %xmm8
    addsd   %xmm8,  %xmm7
    movsd   OFR+32(%rbp), %xmm8
    mulsd   %xmm3,  %xmm8
    subsd   %xmm8,  %xmm7
    divsd   %xmm5,  %xmm7
    movsd   %xmm7, 32(%rax)
    jmp     .Lnext

/* ---------------- store left physical flux ---------------- */
.Lout_left:
    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax
    movsd   OFL+0(%rbp),  %xmm1
    movsd   %xmm1,  0(%rax)
    movsd   OFL+8(%rbp),  %xmm1
    movsd   %xmm1,  8(%rax)
    movsd   OFL+16(%rbp), %xmm1
    movsd   %xmm1, 16(%rax)
    movsd   OFL+24(%rbp), %xmm1
    movsd   %xmm1, 24(%rax)
    movsd   OFL+32(%rbp), %xmm1
    movsd   %xmm1, 32(%rax)
    jmp     .Lnext

/* ---------------- store right physical flux ---------------- */
.Lout_right:
    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax
    movsd   OFR+0(%rbp),  %xmm1
    movsd   %xmm1,  0(%rax)
    movsd   OFR+8(%rbp),  %xmm1
    movsd   %xmm1,  8(%rax)
    movsd   OFR+16(%rbp), %xmm1
    movsd   %xmm1, 16(%rax)
    movsd   OFR+24(%rbp), %xmm1
    movsd   %xmm1, 24(%rax)
    movsd   OFR+32(%rbp), %xmm1
    movsd   %xmm1, 32(%rax)
    jmp     .Lnext

/* ---------------- zero flux ---------------- */
.Lzero:
    leaq    (%r10,%r10,4), %rax
    leaq    (%r15,%rax,8), %rax
    pxor    %xmm1, %xmm1
    movsd   %xmm1,  0(%rax)
    movsd   %xmm1,  8(%rax)
    movsd   %xmm1, 16(%rax)
    movsd   %xmm1, 24(%rax)
    movsd   %xmm1, 32(%rax)

.Lnext:
    incq    %r10
    cmpq    ON(%rbp), %r10
    jle     .Lloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
