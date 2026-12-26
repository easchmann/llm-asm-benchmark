/* spark_riemann: HLLC/HLL Riemann solver, x86-64 SysV, SSE2/AVX
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 * xmm0 = tiny, r9 = flux
 */

    .text
    .globl  spark_riemann
    .type   spark_riemann, @function

/* register allocation in loop:
 *   r10 = f (face index)
 *   r11 = L pointer = qp + 7*f  (doubles)
 *   rax = R pointer = qm + 7*(f+1)
 *   rbx = F pointer = flux + 5*f
 *   rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, rdi = n
 *   xmm15 = tiny
 *
 * local stack frame (rsp based), 16-byte aligned:
 *   0   .. 39   UL[5]
 *   40  .. 79   UR[5]
 *   80  .. 119  FL[5]
 *   120 .. 159  FR[5]
 *   160 .. 199  US[5]
 *   200 .. 207  scratch
 * total 224 bytes
 */

#define UL_OFF    0
#define UR_OFF    40
#define FL_OFF    80
#define FR_OFF    120
#define US_OFF    160
#define SCR_OFF   200
#define FRAMESZ   224

spark_riemann:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $FRAMESZ, %rsp

    vmovsd  %xmm0, %xmm0, %xmm15        /* tiny */
    movq    %r9, %rbp                   /* flux base */

    xorq    %r10, %r10                  /* f = 0 */

.Lloop:
    cmpq    %rdi, %r10
    jg      .Ldone

    /* L = qp + 7*f, R = qm + 7*(f+1) */
    movq    %r10, %r11
    imulq   $56, %r11, %r11             /* 7*8*f */
    leaq    (%rdx,%r11), %r11           /* L */
    leaq    56(%rsi,%r11), %rax
    subq    %rdx, %rax
    addq    %rdx, %rax
    /* above is awkward; recompute R directly */
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $56, %rax, %rax
    leaq    (%rsi,%rax), %rax           /* R */

    movq    %r10, %rbx
    imulq   $40, %rbx, %rbx
    leaq    (%rbp,%rbx), %rbx           /* F = flux + 5*f */

    /* load primary scalars */
    vmovsd  0(%r11), %xmm1              /* rL */
    vmovsd  8(%r11), %xmm2              /* uL */
    vmovsd  32(%r11), %xmm3             /* pL */
    vmovsd  0(%rax), %xmm4              /* rR */
    vmovsd  8(%rax), %xmm5              /* uR */
    vmovsd  32(%rax), %xmm6             /* pR */

    /* tiny guard: if any of rL,rR,pL,pR is in (0, tiny) -> zero flux */
    vxorpd  %xmm0, %xmm0, %xmm0         /* 0.0 */

    vcmpltsd %xmm15, %xmm1, %xmm7       /* rL < tiny */
    vcmpltsd %xmm1, %xmm0, %xmm8        /* 0 < rL  => rL > 0 */
    vandpd  %xmm8, %xmm7, %xmm7
    vcmpltsd %xmm15, %xmm4, %xmm9
    vcmpltsd %xmm4, %xmm0, %xmm10
    vandpd  %xmm10, %xmm9, %xmm9
    vorpd   %xmm9, %xmm7, %xmm7
    vcmpltsd %xmm15, %xmm3, %xmm9
    vcmpltsd %xmm3, %xmm0, %xmm10
    vandpd  %xmm10, %xmm9, %xmm9
    vorpd   %xmm9, %xmm7, %xmm7
    vcmpltsd %xmm15, %xmm6, %xmm9
    vcmpltsd %xmm6, %xmm0, %xmm10
    vandpd  %xmm10, %xmm9, %xmm9
    vorpd   %xmm9, %xmm7, %xmm7

    vmovmskpd %xmm7, %r9d
    testl   $1, %r9d
    jz      .Lno_tiny

    /* F[0..4] = 0 */
    vmovsd  %xmm0, 0(%rbx)
    vmovsd  %xmm0, 8(%rbx)
    vmovsd  %xmm0, 16(%rbx)
    vmovsd  %xmm0, 24(%rbx)
    vmovsd  %xmm0, 32(%rbx)
    jmp     .Lnext

.Lno_tiny:
    /* cL = sqrt(L[GAMC]*pL/rL), cR = sqrt(R[GAMC]*pR/rR) */
    vmovsd  40(%r11), %xmm7             /* gamcL */
    vmulsd  %xmm3, %xmm7, %xmm7
    vdivsd  %xmm1, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7         /* cL -> xmm7 */

    vmovsd  40(%rax), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vdivsd  %xmm4, %xmm8, %xmm8
    vsqrtsd %xmm8, %xmm8, %xmm8         /* cR -> xmm8 */

    /* SL = min(uL-cL, uR-cR) with C semantics: a < b ? a : b */
    vsubsd  %xmm7, %xmm2, %xmm9         /* uL-cL */
    vsubsd  %xmm8, %xmm5, %xmm10        /* uR-cR */
    /* a<b ? a : b  == minsd(b, a) ordering: minsd dst,src -> if src<dst? */
    /* Use explicit compare+blend to match ternary exactly. */
    vcmpltsd %xmm10, %xmm9, %xmm11      /* (uL-cL) < (uR-cR) */
    vblendvpd %xmm11, %xmm9, %xmm10, %xmm11   /* mask?xmm9:xmm10 */
    vmovsd  %xmm11, %xmm11, %xmm13      /* SL -> xmm13 */

    vaddsd  %xmm7, %xmm2, %xmm9         /* uL+cL */
    vaddsd  %xmm8, %xmm5, %xmm10        /* uR+cR */
    vcmpltsd %xmm9, %xmm10, %xmm11      /* (uL+cL) > (uR+cR) */
    vblendvpd %xmm11, %xmm9, %xmm10, %xmm11
    vmovsd  %xmm11, %xmm11, %xmm14      /* SR -> xmm14 */

    /* ---- UL ---- */
    vmovsd  16(%r11), %xmm9             /* vyL */
    vmovsd  24(%r11), %xmm10            /* vzL */
    vmulsd  %xmm2, %xmm2, %xmm11        /* vx*vx */
    vmulsd  %xmm9, %xmm9, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm10, %xmm10, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11      /* u2L */

    vmovsd  %xmm1, UL_OFF+0(%rsp)       /* UL[0] = rL */
    vmulsd  %xmm2, %xmm1, %xmm12
    vmovsd  %xmm12, UL_OFF+8(%rsp)      /* rL*vx */
    vmulsd  %xmm9, %xmm1, %xmm12
    vmovsd  %xmm12, UL_OFF+16(%rsp)
    vmulsd  %xmm10, %xmm1, %xmm12
    vmovsd  %xmm12, UL_OFF+24(%rsp)
    vmovsd  .Lhalf(%rip), %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12       /* 0.5*rL */
    vmulsd  %xmm11, %xmm12, %xmm12      /* 0.5*rL*u2L */
    vaddsd  48(%r11), %xmm12, %xmm12    /* + rhoeL */
    vmovsd  %xmm12, UL_OFF+32(%rsp)

    /* ---- FL ---- */
    vmulsd  %xmm2, %xmm1, %xmm11        /* FL0 = rL*uL */
    vmovsd  %xmm11, FL_OFF+0(%rsp)
    vmulsd  %xmm2, %xmm11, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, FL_OFF+8(%rsp)
    vmulsd  %xmm9, %xmm11, %xmm0
    vmovsd  %xmm0, FL_OFF+16(%rsp)
    vmulsd  %xmm10, %xmm11, %xmm0
    vmovsd  %xmm0, FL_OFF+24(%rsp)
    vaddsd  %xmm3, %xmm12, %xmm0        /* UL[4]+pL */
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, FL_OFF+32(%rsp)

    /* ---- UR ---- */
    vmovsd  16(%rax), %xmm9             /* vyR */
    vmovsd  24(%rax), %xmm10            /* vzR */
    vmulsd  %xmm5, %xmm5, %xmm11
    vmulsd  %xmm9, %xmm9, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm10, %xmm10, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11      /* u2R */

    vmovsd  %xmm4, UR_OFF+0(%rsp)
    vmulsd  %xmm5, %xmm4, %xmm12
    vmovsd  %xmm12, UR_OFF+8(%rsp)
    vmulsd  %xmm9, %xmm4, %xmm12
    vmovsd  %xmm12, UR_OFF+16(%rsp)
    vmulsd  %xmm10, %xmm4, %xmm12
    vmovsd  %xmm12, UR_OFF+24(%rsp)
    vmovsd  .Lhalf(%rip), %xmm12
    vmulsd  %xmm4, %xmm12, %xmm12
    vmulsd  %xmm11, %xmm12, %xmm12
    vaddsd  48(%rax), %xmm12, %xmm12
    vmovsd  %xmm12, UR_OFF+32(%rsp)

    /* ---- FR ---- */
    vmulsd  %xmm5, %xmm4, %xmm11        /* FR0 = rR*uR */
    vmovsd  %xmm11, FR_OFF+0(%rsp)
    vmulsd  %xmm5, %xmm11, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, FR_OFF+8(%rsp)
    vmulsd  %xmm9, %xmm11, %xmm0
    vmovsd  %xmm0, FR_OFF+16(%rsp)
    vmulsd  %xmm10, %xmm11, %xmm0
    vmovsd  %xmm0, FR_OFF+24(%rsp)
    vaddsd  %xmm6, %xmm12, %xmm0        /* UR[4]+pR */
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, FR_OFF+32(%rsp)

    /* ---- hybrid HLL branch ---- */
    testq   %r8, %r8
    jz      .Lhllc
    cmpq    $0, (%rcx,%r10,8)           /* shock[f] */
    jne     .Ldo_hll
    cmpq    $0, 8(%rcx,%r10,8)          /* shock[f+1] */
    je      .Lhllc

.Ldo_hll:
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm13               /* SL vs 0 */
    ja      .Lcopy_FL                   /* SL > 0 */
    vcomisd %xmm14, %xmm0               /* 0 vs SR */
    ja      .Lcopy_FR                   /* SR < 0 */

    /* F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL) */
    vsubsd  %xmm13, %xmm14, %xmm9       /* SR-SL */
    vmulsd  %xmm13, %xmm14, %xmm10      /* SR*SL */
    xorl    %r9d, %r9d
.Lhll_v:
    vmovsd  FL_OFF(%rsp,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0        /* SR*FL */
    vmovsd  FR_OFF(%rsp,%r9,8), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1        /* SL*FR */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  UR_OFF(%rsp,%r9,8), %xmm1
    vsubsd  UL_OFF(%rsp,%r9,8), %xmm1, %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r9,8)
    incq    %r9
    cmpq    $5, %r9
    jb      .Lhll_v
    jmp     .Lnext

.Lhllc:
    vxorpd  %xmm0, %xmm0, %xmm0
    vcomisd %xmm0, %xmm13               /* SL vs 0 */
    jae     .Lcopy_FL                   /* SL >= 0 (and not NaN) */

    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
     *    / (rR*(SR-uR) - rL*(SL-uL)) */
    vsubsd  %xmm5, %xmm14, %xmm9        /* nR = SR-uR */
    vsubsd  %xmm2, %xmm13, %xmm10       /* nL = SL-uL */

    vmulsd  %xmm5, %xmm4, %xmm11        /* rR*uR */
    vmulsd  %xmm9, %xmm11, %xmm11       /* rR*uR*nR */
    vmulsd  %xmm2, %xmm1, %xmm12        /* rL*uL */
    vmulsd  %xmm10, %xmm12, %xmm12      /* rL*uL*nL */
    vsubsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm3, %xmm11, %xmm11
    vsubsd  %xmm6, %xmm11, %xmm11       /* numerator */

    vmulsd  %xmm9, %xmm4, %xmm12        /* rR*nR */
    vmulsd  %xmm10, %xmm1, %xmm0        /* rL*nL */
    vsubsd  %xmm0, %xmm12, %xmm12       /* denominator */
    vdivsd  %xmm12, %xmm11, %xmm11      /* qs -> xmm11 */

    /* dL = SL - qs, dR = SR - qs */
    vsubsd  %xmm11, %xmm13, %xmm12      /* dL */
    vsubsd  %xmm11, %xmm14, %xmm0       /* dR */
    vmovsd  %xmm0, SCR_OFF(%rsp)        /* save dR */

    /* ps = rL*nL*(qs-uL) + pL */
    vmulsd  %xmm10, %xmm1, %xmm0        /* rL*nL */
    vsubsd  %xmm2, %xmm11, %xmm7        /* qs-uL */
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0         /* ps -> xmm0 */

    vxorpd  %xmm8, %xmm8, %xmm8
    vcomisd %xmm8, %xmm11               /* qs vs 0 */
    jb      .Lhllc_right                /* qs < 0 */

    /* ---- left star state ---- */
    /* US[0] = UL[0]*nL/dL */
    vmovsd  UL_OFF+0(%rsp), %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vdivsd  %xmm12, %xmm7, %xmm7
    vmovsd  %xmm7, US_OFF+0(%rsp)
    vmulsd  %xmm11, %xmm7, %xmm8
    vmovsd  %xmm8, US_OFF+8(%rsp)
    vmovsd  UL_OFF+16(%rsp), %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vdivsd  %xmm12, %xmm7, %xmm7
    vmovsd  %xmm7, US_OFF+16(%rsp)
    vmovsd  UL_OFF+24(%rsp), %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vdivsd  %xmm12, %xmm7, %xmm7
    vmovsd  %xmm7, US_OFF+24(%rsp)
    vmovsd  UL_OFF+32(%rsp), %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vdivsd  %xmm12, %xmm7, %xmm7        /* UL[4]*nL/dL */
    vmulsd  %xmm11, %xmm0, %xmm8        /* ps*qs */
    vmulsd  %xmm2, %xmm3, %xmm9         /* pL*uL */
    vsubsd  %xmm9, %xmm8, %xmm8
    vdivsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  %xmm7, US_OFF+32(%rsp)

    /* F[v] = FL[v] + SL*(US[v]-UL[v]) */
    vmovsd  %xmm13, %xmm13, %xmm9       /* S = SL */
    leaq    UL_OFF(%rsp), %r12
    leaq    FL_OFF(%rsp), %r13
    jmp     .Lstar_combine

.Lhllc_right:
    vxorpd  %xmm8, %xmm8, %xmm8
    vcomisd %xmm8, %xmm14               /* SR vs 0 */
    jb      .Lcopy_FR                   /* SR < 0 */

    /* ---- right star state ---- */
    vmovsd  SCR_OFF(%rsp), %xmm12       /* dR */
    vmovsd  UR_OFF+0(%rsp), %xmm7
    vmulsd  %xmm9, %xmm7, %xmm7         /* nR in xmm9 */
    vdivsd  %xmm12, %xmm7, %xmm7
    vmovsd  %xmm7, US_OFF+0(%rsp)
    vmulsd  %xmm11, %xmm7, %xmm8
    vmovsd  %xmm8, US_OFF+8(%rsp)
    vmovsd  UR_OFF+16(%rsp), %xmm7
    vmulsd  %xmm9, %xmm7, %xmm7
    vdivsd  %xmm12, %xmm7, %xmm7
    vmovsd  %xmm7, US_OFF+16(%rsp)
    vmovsd  UR_OFF+24(%rsp), %xmm7
    vmulsd  %xmm9, %xmm7, %xmm7
    vdivsd  %xmm12, %xmm7, %xmm7
    vmovsd  %xmm7, US_OFF+24(%rsp)
    vmovsd  UR_OFF+32(%rsp), %xmm7
    vmulsd  %xmm9, %xmm7, %xmm7
    vdivsd  %xmm12, %xmm7, %xmm7
    vmulsd  %xmm11, %xmm0, %xmm8        /* ps*qs */
    vmulsd  %xmm5, %xmm6, %xmm1         /* pR*uR */
    vsubsd  %xmm1, %xmm8, %xmm8
    vdivsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  %xmm7, US_OFF+32(%rsp)

    vmovsd  %xmm14, %xmm14, %xmm9       /* S = SR */
    leaq    UR_OFF(%rsp), %r12
    leaq    FR_OFF(%rsp), %r13
    /* fall through */

.Lstar_combine:
    xorl    %r9d, %r9d
.Lsc_v:
    vmovsd  US_OFF(%rsp,%r9,8), %xmm0
    vsubsd  (%r12,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vaddsd  (%r13,%r9,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r9,8)
    incq    %r9
    cmpq    $5, %r9
    jb      .Lsc_v
    jmp     .Lnext

.Lcopy_FL:
    vmovupd FL_OFF+0(%rsp), %ymm0
    vmovupd %ymm0, 0(%rbx)
    vmovsd  FL_OFF+32(%rsp), %xmm1
    vmovsd  %xmm1, 32(%rbx)
    vzeroupper
    jmp     .Lnext

.Lcopy_FR:
    vmovupd FR_OFF+0(%rsp), %ymm0
    vmovupd %ymm0, 0(%rbx)
    vmovsd  FR_OFF+32(%rsp), %xmm1
    vmovsd  %xmm1, 32(%rbx)
    vzeroupper
    jmp     .Lnext

.Lnext:
    incq    %r10
    jmp     .Lloop

.Ldone:
    vzeroupper
    addq    $FRAMESZ, %rsp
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
    .double 0.5

    .section .note.GNU-stack,"",@progbits
