    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* void spark_riemann(long n, const double *qm, const double *qp,
                      const long *shock, long hybrid, double tiny,
                      double *flux)
   rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux       */

spark_riemann:
    push    %rbx
    vmovapd %xmm0, %xmm15           /* tiny */
    add     $56, %rsi               /* qm + 7*(f+1), f=0 */
    lea     1(%rdi), %rbx           /* n+1 faces */

.Lloop:
    /* ---- small-state test: 0 < x < tiny for rhoL,pL,rhoR,pR ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  (%rdx), %xmm1
    vcomisd %xmm0, %xmm1
    jbe     .Lc1
    vcomisd %xmm15, %xmm1
    jb      .Lzero
.Lc1:
    vmovsd  32(%rdx), %xmm1
    vcomisd %xmm0, %xmm1
    jbe     .Lc2
    vcomisd %xmm15, %xmm1
    jb      .Lzero
.Lc2:
    vmovsd  (%rsi), %xmm1
    vcomisd %xmm0, %xmm1
    jbe     .Lc3
    vcomisd %xmm15, %xmm1
    jb      .Lzero
.Lc3:
    vmovsd  32(%rsi), %xmm1
    vcomisd %xmm0, %xmm1
    jbe     .Lc4
    vcomisd %xmm15, %xmm1
    jb      .Lzero
.Lc4:

    /* ---- sound speeds and signal speeds ---- */
    vmovsd  40(%rdx), %xmm5
    vmulsd  32(%rdx), %xmm5, %xmm5
    vdivsd  (%rdx), %xmm5, %xmm5
    vsqrtsd %xmm5, %xmm5, %xmm5             /* cL */
    vmovsd  40(%rsi), %xmm6
    vmulsd  32(%rsi), %xmm6, %xmm6
    vdivsd  (%rsi), %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6             /* cR */

    vmovsd  8(%rdx), %xmm1                  /* uL */
    vmovsd  8(%rsi), %xmm2                  /* uR */
    vsubsd  %xmm5, %xmm1, %xmm3
    vsubsd  %xmm6, %xmm2, %xmm4
    vminsd  %xmm4, %xmm3, %xmm12            /* SL */
    vaddsd  %xmm5, %xmm1, %xmm3
    vaddsd  %xmm6, %xmm2, %xmm4
    vmaxsd  %xmm4, %xmm3, %xmm11            /* SR */

    /* ---- total energies ---- */
    vmovsd  8(%rdx), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  16(%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  24(%rdx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vmulsd  .LChalf(%rip), %xmm0, %xmm0
    vaddsd  48(%rdx), %xmm0, %xmm14         /* EL */

    vmovsd  8(%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  16(%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  24(%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%rsi), %xmm0, %xmm0
    vmulsd  .LChalf(%rip), %xmm0, %xmm0
    vaddsd  48(%rsi), %xmm0, %xmm13         /* ER */

    /* ---- solver selection ---- */
    test    %r8, %r8
    jz      .Lhllc
    mov     (%rcx), %rax
    or      8(%rcx), %rax
    jnz     .Lhlle

/* =============================== HLLC =============================== */
.Lhllc:
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm12
    jae     .LFL                            /* SL >= 0 */

    vmovsd  8(%rdx), %xmm1
    vsubsd  %xmm1, %xmm12, %xmm1            /* NL = SL - uL */
    vmovsd  8(%rsi), %xmm2
    vsubsd  %xmm2, %xmm11, %xmm2            /* NR = SR - uR */

    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3             /* rhoL*NL */
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4             /* rhoR*NR */
    vsubsd  %xmm3, %xmm4, %xmm5             /* denominator */

    vmovsd  (%rsi), %xmm6
    vmulsd  8(%rsi), %xmm6, %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6             /* rhoR uR NR */
    vmovsd  (%rdx), %xmm7
    vmulsd  8(%rdx), %xmm7, %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7             /* rhoL uL NL */
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  32(%rdx), %xmm6, %xmm6
    vsubsd  32(%rsi), %xmm6, %xmm6
    vdivsd  %xmm5, %xmm6, %xmm10            /* q* */

    vsubsd  8(%rdx), %xmm10, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  32(%rdx), %xmm0, %xmm9          /* p* */

    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm10
    jae     .LstarL                         /* q* >= 0 */
    vcomisd %xmm0, %xmm11
    jae     .LstarR                         /* SR >= 0 */
    jmp     .LFR

/* ---- F_L + SL*(U*_L - U_L) ---- */
.LstarL:
    vmovsd  8(%rdx), %xmm5                  /* uL */
    vsubsd  %xmm5, %xmm12, %xmm1            /* NL */
    vsubsd  %xmm10, %xmm12, %xmm2           /* DL */
    vmovsd  (%rdx), %xmm3                   /* rhoL */
    vmulsd  %xmm1, %xmm3, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4             /* k = rhoL NL / DL */
    vmulsd  %xmm5, %xmm3, %xmm6             /* rhoL*uL */

    vsubsd  %xmm3, %xmm4, %xmm7
    vmulsd  %xmm12, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r9)

    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  32(%rdx), %xmm7, %xmm7
    vmulsd  %xmm10, %xmm4, %xmm8
    vsubsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  %xmm7, 8(%r9)

    vmovsd  16(%rdx), %xmm0
    vmulsd  %xmm0, %xmm6, %xmm7
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovapd %xmm0, %xmm8
    vmulsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vsubsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, 16(%r9)

    vmovsd  24(%rdx), %xmm0
    vmulsd  %xmm0, %xmm6, %xmm7
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovapd %xmm0, %xmm8
    vmulsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vsubsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, 24(%r9)

    vmulsd  %xmm1, %xmm14, %xmm7            /* EL*NL */
    vmulsd  %xmm10, %xmm9, %xmm8            /* p* q* */
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  32(%rdx), %xmm8
    vmulsd  %xmm5, %xmm8, %xmm8             /* pL*uL */
    vsubsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm2, %xmm7, %xmm7
    vsubsd  %xmm14, %xmm7, %xmm7
    vmulsd  %xmm12, %xmm7, %xmm7
    vaddsd  32(%rdx), %xmm14, %xmm8
    vmulsd  %xmm5, %xmm8, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm7
    vmovsd  %xmm7, 32(%r9)
    jmp     .Lnext

/* ---- F_R + SR*(U*_R - U_R) ---- */
.LstarR:
    vmovsd  8(%rsi), %xmm5
    vsubsd  %xmm5, %xmm11, %xmm1            /* NR */
    vsubsd  %xmm10, %xmm11, %xmm2           /* DR */
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4             /* k */
    vmulsd  %xmm5, %xmm3, %xmm6

    vsubsd  %xmm3, %xmm4, %xmm7
    vmulsd  %xmm11, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r9)

    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  32(%rsi), %xmm7, %xmm7
    vmulsd  %xmm10, %xmm4, %xmm8
    vsubsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm11, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  %xmm7, 8(%r9)

    vmovsd  16(%rsi), %xmm0
    vmulsd  %xmm0, %xmm6, %xmm7
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovapd %xmm0, %xmm8
    vmulsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vsubsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, 16(%r9)

    vmovsd  24(%rsi), %xmm0
    vmulsd  %xmm0, %xmm6, %xmm7
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovapd %xmm0, %xmm8
    vmulsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vsubsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, 24(%r9)

    vmulsd  %xmm1, %xmm13, %xmm7
    vmulsd  %xmm10, %xmm9, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  32(%rsi), %xmm8
    vmulsd  %xmm5, %xmm8, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm2, %xmm7, %xmm7
    vsubsd  %xmm13, %xmm7, %xmm7
    vmulsd  %xmm11, %xmm7, %xmm7
    vaddsd  32(%rsi), %xmm13, %xmm8
    vmulsd  %xmm5, %xmm8, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm7
    vmovsd  %xmm7, 32(%r9)
    jmp     .Lnext

/* =============================== HLLE =============================== */
.Lhlle:
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm12
    ja      .LFL                            /* SL > 0 */
    vcomisd %xmm0, %xmm11
    jb      .LFR                            /* SR < 0 */

    vsubsd  %xmm12, %xmm11, %xmm2           /* SR - SL */
    vmulsd  %xmm12, %xmm11, %xmm3           /* SR*SL */
    vmovsd  (%rdx), %xmm4                   /* rhoL */
    vmovsd  8(%rdx), %xmm5                  /* uL */
    vmulsd  %xmm5, %xmm4, %xmm6             /* rhoL*uL */
    vmovsd  (%rsi), %xmm7                   /* rhoR */
    vmovsd  8(%rsi), %xmm8                  /* uR */
    vmulsd  %xmm8, %xmm7, %xmm9             /* rhoR*uR */

    /* mass */
    vmulsd  %xmm11, %xmm6, %xmm0
    vmulsd  %xmm12, %xmm9, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vsubsd  %xmm4, %xmm7, %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    /* x-momentum */
    vmulsd  %xmm5, %xmm6, %xmm0
    vaddsd  32(%rdx), %xmm0, %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm9, %xmm1
    vaddsd  32(%rsi), %xmm1, %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vsubsd  %xmm6, %xmm9, %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r9)

    /* y-momentum */
    vmovsd  16(%rdx), %xmm10
    vmulsd  %xmm10, %xmm6, %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vmovsd  16(%rsi), %xmm1
    vmulsd  %xmm1, %xmm9, %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm10, %xmm10
    vmovsd  16(%rsi), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm10, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%r9)

    /* z-momentum */
    vmovsd  24(%rdx), %xmm10
    vmulsd  %xmm10, %xmm6, %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vmovsd  24(%rsi), %xmm1
    vmulsd  %xmm1, %xmm9, %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm10, %xmm10
    vmovsd  24(%rsi), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm10, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%r9)

    /* energy */
    vaddsd  32(%rdx), %xmm14, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vaddsd  32(%rsi), %xmm13, %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vsubsd  %xmm14, %xmm13, %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext

/* ---- pure left flux ---- */
.LFL:
    vmovsd  (%rdx), %xmm3
    vmovsd  8(%rdx), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm6
    vmovsd  %xmm6, (%r9)
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  32(%rdx), %xmm7, %xmm7
    vmovsd  %xmm7, 8(%r9)
    vmulsd  16(%rdx), %xmm6, %xmm7
    vmovsd  %xmm7, 16(%r9)
    vmulsd  24(%rdx), %xmm6, %xmm7
    vmovsd  %xmm7, 24(%r9)
    vaddsd  32(%rdx), %xmm14, %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vmovsd  %xmm7, 32(%r9)
    jmp     .Lnext

/* ---- pure right flux ---- */
.LFR:
    vmovsd  (%rsi), %xmm3
    vmovsd  8(%rsi), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm6
    vmovsd  %xmm6, (%r9)
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  32(%rsi), %xmm7, %xmm7
    vmovsd  %xmm7, 8(%r9)
    vmulsd  16(%rsi), %xmm6, %xmm7
    vmovsd  %xmm7, 16(%r9)
    vmulsd  24(%rsi), %xmm6, %xmm7
    vmovsd  %xmm7, 24(%r9)
    vaddsd  32(%rsi), %xmm13, %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vmovsd  %xmm7, 32(%r9)
    jmp     .Lnext

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    vmovsd  %xmm0, 8(%r9)
    vmovsd  %xmm0, 16(%r9)
    vmovsd  %xmm0, 24(%r9)
    vmovsd  %xmm0, 32(%r9)

.Lnext:
    add     $56, %rdx
    add     $56, %rsi
    add     $8, %rcx
    add     $40, %r9
    dec     %rbx
    jnz     .Lloop

    pop     %rbx
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LChalf:
    .quad 0x3fe0000000000000        /* 0.5 */
