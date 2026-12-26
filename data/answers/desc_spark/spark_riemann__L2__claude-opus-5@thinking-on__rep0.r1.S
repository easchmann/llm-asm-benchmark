/* spark_riemann: HLLC Riemann solver with HLLE switch
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 * xmm0 = tiny, r9 = flux
 */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_riemann
    .type  spark_riemann, @function

/* ---------------- stack frame (offsets from %rsp) ----------------
 *    0..39    FL[0..4]
 *   40..79    FR[0..4]
 *   80..119   UL[0..4]
 *  120..159   UR[0..4]
 *  160        EL
 *  168        ER
 *  176        qstar
 *  184        pstar
 *  192        NL
 *  200        NR
 *  208        DL
 *  216        DR
 * ---------------------------------------------------------------- */

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    sub     $264, %rsp

    lea     1(%rdi), %r10          /* iteration count = n+1 */
    mov     %rdx, %rax             /* left  state ptr = qp + 56*f  */
    lea     56(%rsi), %rbx         /* right state ptr = qm + 56*(f+1) */
    vmovapd %xmm0, %xmm15          /* tiny */

.Lloop:
    /* ---------------- load primitive states ---------------- */
    vmovsd    (%rax), %xmm0        /* rhoL */
    vmovsd   8(%rax), %xmm1        /* uL   */
    vmovsd  16(%rax), %xmm2        /* vL   */
    vmovsd  24(%rax), %xmm3        /* wL   */
    vmovsd  32(%rax), %xmm4        /* pL   */
    vmovsd    (%rbx), %xmm5        /* rhoR */
    vmovsd   8(%rbx), %xmm6        /* uR   */
    vmovsd  16(%rbx), %xmm7        /* vR   */
    vmovsd  24(%rbx), %xmm8        /* wR   */
    vmovsd  32(%rbx), %xmm9        /* pR   */

    /* ---------------- "tiny" test ---------------- */
    vxorpd  %xmm10, %xmm10, %xmm10
    vcomisd %xmm10, %xmm0          /* rhoL > 0 ? */
    jbe     .Lc2
    vcomisd %xmm15, %xmm0          /* rhoL < tiny ? */
    jb      .Lzero
.Lc2:
    vcomisd %xmm10, %xmm4
    jbe     .Lc3
    vcomisd %xmm15, %xmm4
    jb      .Lzero
.Lc3:
    vcomisd %xmm10, %xmm5
    jbe     .Lc4
    vcomisd %xmm15, %xmm5
    jb      .Lzero
.Lc4:
    vcomisd %xmm10, %xmm9
    jbe     .Lok
    vcomisd %xmm15, %xmm9
    jb      .Lzero
.Lok:

    /* ---------------- sound speeds, SL, SR ---------------- */
    vmovsd  40(%rax), %xmm11       /* gammaL */
    vmulsd  %xmm4,  %xmm11, %xmm11 /* gL*pL */
    vdivsd  %xmm0,  %xmm11, %xmm11 /* /rhoL */
    vsqrtsd %xmm11, %xmm11, %xmm11 /* cL */
    vmovsd  40(%rbx), %xmm12       /* gammaR */
    vmulsd  %xmm9,  %xmm12, %xmm12
    vdivsd  %xmm5,  %xmm12, %xmm12
    vsqrtsd %xmm12, %xmm12, %xmm12 /* cR */

    vsubsd  %xmm11, %xmm1,  %xmm13 /* uL - cL */
    vsubsd  %xmm12, %xmm6,  %xmm14 /* uR - cR */
    vminsd  %xmm14, %xmm13, %xmm13 /* SL */

    vaddsd  %xmm11, %xmm1,  %xmm11 /* uL + cL */
    vaddsd  %xmm12, %xmm6,  %xmm12 /* uR + cR */
    vmaxsd  %xmm12, %xmm11, %xmm14 /* SR */

    /* ---------------- EL, ER ---------------- */
    vmulsd  %xmm1,  %xmm1,  %xmm11
    vmulsd  %xmm2,  %xmm2,  %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm3,  %xmm3,  %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11      /* |uL|^2 */
    vmulsd  %xmm0,  %xmm11, %xmm11      /* rhoL*|uL|^2 */
    vmulsd  .Lhalf(%rip), %xmm11, %xmm11
    vaddsd  48(%rax), %xmm11, %xmm11    /* EL */
    vmovsd  %xmm11, 160(%rsp)

    vmulsd  %xmm6,  %xmm6,  %xmm10
    vmulsd  %xmm7,  %xmm7,  %xmm12
    vaddsd  %xmm12, %xmm10, %xmm10
    vmulsd  %xmm8,  %xmm8,  %xmm12
    vaddsd  %xmm12, %xmm10, %xmm10      /* |uR|^2 */
    vmulsd  %xmm5,  %xmm10, %xmm10
    vmulsd  .Lhalf(%rip), %xmm10, %xmm10
    vaddsd  48(%rbx), %xmm10, %xmm10    /* ER */
    vmovsd  %xmm10, 168(%rsp)

    /* ---------------- UL, FL ---------------- */
    vmovsd  %xmm0,  80(%rsp)            /* rhoL */
    vmulsd  %xmm0,  %xmm1,  %xmm12      /* rhoL*uL */
    vmovsd  %xmm12, 88(%rsp)
    vmulsd  %xmm0,  %xmm2,  %xmm10
    vmovsd  %xmm10, 96(%rsp)            /* rhoL*vL */
    vmulsd  %xmm0,  %xmm3,  %xmm10
    vmovsd  %xmm10, 104(%rsp)           /* rhoL*wL */
    vmovsd  %xmm11, 112(%rsp)           /* EL */

    vmovsd  %xmm12, 0(%rsp)             /* FL0 = rhoL*uL */
    vmulsd  %xmm1,  %xmm12, %xmm10
    vaddsd  %xmm4,  %xmm10, %xmm10
    vmovsd  %xmm10, 8(%rsp)             /* FL1 */
    vmulsd  %xmm2,  %xmm12, %xmm10
    vmovsd  %xmm10, 16(%rsp)            /* FL2 */
    vmulsd  %xmm3,  %xmm12, %xmm10
    vmovsd  %xmm10, 24(%rsp)            /* FL3 */
    vaddsd  %xmm4,  %xmm11, %xmm10      /* EL+pL */
    vmulsd  %xmm1,  %xmm10, %xmm10
    vmovsd  %xmm10, 32(%rsp)            /* FL4 */

    /* ---------------- UR, FR ---------------- */
    vmovsd  168(%rsp), %xmm11           /* ER */
    vmovsd  %xmm5,  120(%rsp)
    vmulsd  %xmm5,  %xmm6,  %xmm12      /* rhoR*uR */
    vmovsd  %xmm12, 128(%rsp)
    vmulsd  %xmm5,  %xmm7,  %xmm10
    vmovsd  %xmm10, 136(%rsp)           /* rhoR*vR */
    vmulsd  %xmm5,  %xmm8,  %xmm10
    vmovsd  %xmm10, 144(%rsp)           /* rhoR*wR */
    vmovsd  %xmm11, 152(%rsp)           /* ER */

    vmovsd  %xmm12, 40(%rsp)            /* FR0 */
    vmulsd  %xmm6,  %xmm12, %xmm10
    vaddsd  %xmm9,  %xmm10, %xmm10
    vmovsd  %xmm10, 48(%rsp)            /* FR1 */
    vmulsd  %xmm7,  %xmm12, %xmm10
    vmovsd  %xmm10, 56(%rsp)            /* FR2 */
    vmulsd  %xmm8,  %xmm12, %xmm10
    vmovsd  %xmm10, 64(%rsp)            /* FR3 */
    vaddsd  %xmm9,  %xmm11, %xmm10      /* ER+pR */
    vmulsd  %xmm6,  %xmm10, %xmm10
    vmovsd  %xmm10, 72(%rsp)            /* FR4 */

    /* ---------------- NL, NR ---------------- */
    vsubsd  %xmm1,  %xmm13, %xmm11      /* NL = SL - uL */
    vsubsd  %xmm6,  %xmm14, %xmm12      /* NR = SR - uR */
    vmovsd  %xmm11, 192(%rsp)
    vmovsd  %xmm12, 200(%rsp)

    /* ---------------- qstar ---------------- */
    vmovsd  40(%rsp), %xmm2
    vmulsd  %xmm12, %xmm2,  %xmm2       /* rhoR*uR*NR */
    vmovsd  0(%rsp),  %xmm3
    vmulsd  %xmm11, %xmm3,  %xmm3       /* rhoL*uL*NL */
    vsubsd  %xmm3,  %xmm2,  %xmm2
    vaddsd  %xmm4,  %xmm2,  %xmm2
    vsubsd  %xmm9,  %xmm2,  %xmm2       /* numerator */
    vmulsd  %xmm12, %xmm5,  %xmm3       /* rhoR*NR */
    vmulsd  %xmm11, %xmm0,  %xmm7       /* rhoL*NL */
    vsubsd  %xmm7,  %xmm3,  %xmm3       /* denominator */
    vdivsd  %xmm3,  %xmm2,  %xmm2       /* qstar */
    vmovsd  %xmm2,  176(%rsp)

    /* ---------------- pstar ---------------- */
    vsubsd  %xmm1,  %xmm2,  %xmm8       /* qstar - uL */
    vmulsd  %xmm7,  %xmm8,  %xmm8
    vaddsd  %xmm4,  %xmm8,  %xmm8       /* pstar */
    vmovsd  %xmm8,  184(%rsp)

    /* ---------------- DL, DR ---------------- */
    vsubsd  %xmm2,  %xmm13, %xmm3
    vmovsd  %xmm3,  208(%rsp)
    vsubsd  %xmm2,  %xmm14, %xmm3
    vmovsd  %xmm3,  216(%rsp)

    /* ---------------- choose solver ---------------- */
    test    %r8, %r8
    jz      .Lhllc
    cmpq    $0, (%rcx)
    jne     .Lhlle
    cmpq    $0, 8(%rcx)
    jne     .Lhlle

/* ======================= HLLC ======================= */
.Lhllc:
    vxorpd  %xmm10, %xmm10, %xmm10
    vcomisd %xmm10, %xmm13              /* SL >= 0 ? */
    jae     .LcopyFL
    vcomisd %xmm10, %xmm2               /* qstar >= 0 ? */
    jae     .LhllcL
    vcomisd %xmm10, %xmm14              /* SR >= 0 ? */
    jae     .LhllcR
    jmp     .LcopyFR

.LhllcL:
    vmovsd  208(%rsp), %xmm3            /* DL */
    vdivsd  %xmm3,  %xmm7,  %xmm7       /* mL = rhoL*NL/DL */
    /* component 0 */
    vsubsd  80(%rsp), %xmm7, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10
    vaddsd  0(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 0(%r9)
    /* component 1 */
    vmulsd  %xmm2,  %xmm7,  %xmm10
    vsubsd  88(%rsp), %xmm10, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10
    vaddsd  8(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 8(%r9)
    /* component 2 */
    vmovsd  96(%rsp), %xmm10
    vmulsd  %xmm11, %xmm10, %xmm10
    vdivsd  %xmm3,  %xmm10, %xmm10
    vsubsd  96(%rsp), %xmm10, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10
    vaddsd  16(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 16(%r9)
    /* component 3 */
    vmovsd  104(%rsp), %xmm10
    vmulsd  %xmm11, %xmm10, %xmm10
    vdivsd  %xmm3,  %xmm10, %xmm10
    vsubsd  104(%rsp), %xmm10, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10
    vaddsd  24(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 24(%r9)
    /* component 4 */
    vmovsd  160(%rsp), %xmm10           /* EL */
    vmulsd  %xmm11, %xmm10, %xmm10      /* EL*NL */
    vmulsd  %xmm2,  %xmm8,  %xmm7       /* pstar*qstar */
    vaddsd  %xmm7,  %xmm10, %xmm10
    vmulsd  %xmm1,  %xmm4,  %xmm7       /* pL*uL */
    vsubsd  %xmm7,  %xmm10, %xmm10
    vdivsd  %xmm3,  %xmm10, %xmm10
    vsubsd  112(%rsp), %xmm10, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10
    vaddsd  32(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r9)
    jmp     .Lnext

.LhllcR:
    vmovsd  216(%rsp), %xmm3            /* DR */
    vmulsd  %xmm12, %xmm5,  %xmm7       /* rhoR*NR */
    vdivsd  %xmm3,  %xmm7,  %xmm7       /* mR */
    /* component 0 */
    vsubsd  120(%rsp), %xmm7, %xmm10
    vmulsd  %xmm14, %xmm10, %xmm10
    vaddsd  40(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 0(%r9)
    /* component 1 */
    vmulsd  %xmm2,  %xmm7,  %xmm10
    vsubsd  128(%rsp), %xmm10, %xmm10
    vmulsd  %xmm14, %xmm10, %xmm10
    vaddsd  48(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 8(%r9)
    /* component 2 */
    vmovsd  136(%rsp), %xmm10
    vmulsd  %xmm12, %xmm10, %xmm10
    vdivsd  %xmm3,  %xmm10, %xmm10
    vsubsd  136(%rsp), %xmm10, %xmm10
    vmulsd  %xmm14, %xmm10, %xmm10
    vaddsd  56(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 16(%r9)
    /* component 3 */
    vmovsd  144(%rsp), %xmm10
    vmulsd  %xmm12, %xmm10, %xmm10
    vdivsd  %xmm3,  %xmm10, %xmm10
    vsubsd  144(%rsp), %xmm10, %xmm10
    vmulsd  %xmm14, %xmm10, %xmm10
    vaddsd  64(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 24(%r9)
    /* component 4 */
    vmovsd  168(%rsp), %xmm10           /* ER */
    vmulsd  %xmm12, %xmm10, %xmm10      /* ER*NR */
    vmulsd  %xmm2,  %xmm8,  %xmm7       /* pstar*qstar */
    vaddsd  %xmm7,  %xmm10, %xmm10
    vmulsd  %xmm6,  %xmm9,  %xmm7       /* pR*uR */
    vsubsd  %xmm7,  %xmm10, %xmm10
    vdivsd  %xmm3,  %xmm10, %xmm10
    vsubsd  152(%rsp), %xmm10, %xmm10
    vmulsd  %xmm14, %xmm10, %xmm10
    vaddsd  72(%rsp), %xmm10, %xmm10
    vmovsd  %xmm10, 32(%r9)
    jmp     .Lnext

/* ======================= HLLE ======================= */
.Lhlle:
    vxorpd  %xmm10, %xmm10, %xmm10
    vcomisd %xmm10, %xmm13              /* SL > 0 ? */
    ja      .LcopyFL
    vcomisd %xmm10, %xmm14              /* SR < 0 ? */
    jb      .LcopyFR

    vsubsd  %xmm13, %xmm14, %xmm3       /* SR - SL */
    vmulsd  %xmm13, %xmm14, %xmm7       /* SR * SL */
    xor     %r11, %r11
.LhlleLoop:
    vmovsd  (%rsp,%r11,8), %xmm10       /* FL[i] */
    vmulsd  %xmm14, %xmm10, %xmm10      /* SR*FL */
    vmovsd  40(%rsp,%r11,8), %xmm2      /* FR[i] */
    vmulsd  %xmm13, %xmm2,  %xmm2       /* SL*FR */
    vsubsd  %xmm2,  %xmm10, %xmm10
    vmovsd  120(%rsp,%r11,8), %xmm2     /* UR[i] */
    vsubsd  80(%rsp,%r11,8), %xmm2, %xmm2   /* UR - UL */
    vmulsd  %xmm7,  %xmm2,  %xmm2
    vaddsd  %xmm2,  %xmm10, %xmm10
    vdivsd  %xmm3,  %xmm10, %xmm10
    vmovsd  %xmm10, (%r9,%r11,8)
    inc     %r11
    cmp     $5, %r11
    jl      .LhlleLoop
    jmp     .Lnext

/* ======================= copies ======================= */
.LcopyFL:
    vmovupd 0(%rsp), %ymm0
    vmovupd %ymm0, 0(%r9)
    vmovsd  32(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext

.LcopyFR:
    vmovupd 40(%rsp), %ymm0
    vmovupd %ymm0, 0(%r9)
    vmovsd  72(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovupd %xmm0, 0(%r9)
    vmovupd %xmm0, 16(%r9)
    vmovsd  %xmm0, 32(%r9)

.Lnext:
    add     $56, %rax
    add     $56, %rbx
    add     $8,  %rcx
    add     $40, %r9
    dec     %r10
    jnz     .Lloop

    vzeroupper
    lea     -8(%rbp), %rsp
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
