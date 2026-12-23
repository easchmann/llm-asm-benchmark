    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* Constants */
#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

/* Stack offsets for local arrays */
#define UL_OFF 0
#define UR_OFF 40
#define FL_OFF 80
#define FR_OFF 120
#define US_OFF 160
#define LOCAL_SIZE 200

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $LOCAL_SIZE, %rsp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* qm */
    movq    %rdx, %r14          /* qp */
    movq    %rcx, %r15          /* shock */
    movq    %r8, %rbx           /* hybrid */
    movsd   %xmm0, -8(%rbp)     /* tiny */
    movq    16(%rbp), %r10      /* flux */

    movsd   -8(%rbp), %xmm15    /* tiny in xmm15 */

    xorl    %r11d, %r11d        /* f = 0 */

.Lloop:
    /* check f > n */
    cmpq    %r12, %r11
    jg      .Ldone

    /* Compute pointers */
    imulq   $7, %r11, %rax
    leaq    (%r14,%rax,8), %r8   /* L = qp + 7*f */
    addq    $7, %rax
    leaq    (%r13,%rax,8), %r9   /* R = qm + 7*(f+1) */
    imulq   $5, %r11, %rax
    leaq    (%r10,%rax,8), %rcx  /* F = flux + 5*f */

    /* Load L and R values */
    movsd   (%r8), %xmm0         /* rL */
    movsd   8(%r8), %xmm1        /* uL */
    movsd   32(%r8), %xmm2       /* pL */
    movsd   (%r9), %xmm3         /* rR */
    movsd   8(%r9), %xmm4        /* uR */
    movsd   32(%r9), %xmm5       /* pR */

    /* Tiny check */
    xorpd   %xmm14, %xmm14
    movapd  %xmm0, %xmm6
    cmpltpd %xmm15, %xmm6
    cmpnltpd %xmm14, %xmm6
    movapd  %xmm3, %xmm7
    cmpltpd %xmm15, %xmm7
    cmpnltpd %xmm14, %xmm7
    por     %xmm7, %xmm6
    movapd  %xmm2, %xmm7
    cmpltpd %xmm15, %xmm7
    cmpnltpd %xmm14, %xmm7
    por     %xmm7, %xmm6
    movapd  %xmm5, %xmm7
    cmpltpd %xmm15, %xmm7
    cmpnltpd %xmm14, %xmm7
    por     %xmm6, %xmm7
    movmskpd %xmm7, %eax
    testl   %eax, %eax
    jz      .Lnot_tiny

    /* Zero flux */
    xorpd   %xmm6, %xmm6
    movups  %xmm6, (%rcx)
    movsd   %xmm6, 32(%rcx)
    jmp     .Lnext

.Lnot_tiny:
    /* cL = sqrt(L[GAMC]*pL/rL) */
    movsd   40(%r8), %xmm6
    mulsd   %xmm2, %xmm6
    divsd   %xmm0, %xmm6
    sqrtsd  %xmm6, %xmm6         /* cL */

    /* cR = sqrt(R[GAMC]*pR/rR) */
    movsd   40(%r9), %xmm7
    mulsd   %xmm5, %xmm7
    divsd   %xmm3, %xmm7
    sqrtsd  %xmm7, %xmm7         /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd   %xmm1, %xmm8
    subsd   %xmm6, %xmm8         /* uL - cL */
    movsd   %xmm4, %xmm9
    subsd   %xmm7, %xmm9         /* uR - cR */
    minsd   %xmm9, %xmm8         /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd   %xmm1, %xmm10
    addsd   %xmm6, %xmm10        /* uL + cL */
    movsd   %xmm4, %xmm11
    addsd   %xmm7, %xmm11        /* uR + cR */
    maxsd   %xmm11, %xmm10       /* SR */

    /* Store SL and SR */
    movsd   %xmm8, -16(%rbp)
    movsd   %xmm10, -24(%rbp)

    /* Compute u2L */
    movsd   8(%r8), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   16(%r8), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   24(%r8), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6         /* u2L */

    /* Compute u2R */
    movsd   8(%r9), %xmm7
    mulsd   %xmm7, %xmm7
    movsd   16(%r9), %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm7
    movsd   24(%r9), %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm7         /* u2R */

    /* Build UL */
    movsd   %xmm0, UL_OFF(%rsp)          /* UL[0] */
    movsd   %xmm0, %xmm11
    mulsd   8(%r8), %xmm11
    movsd   %xmm11, UL_OFF+8(%rsp)       /* UL[1] */
    movsd   %xmm0, %xmm11
    mulsd   16(%r8), %xmm11
    movsd   %xmm11, UL_OFF+16(%rsp)      /* UL[2] */
    movsd   %xmm0, %xmm11
    mulsd   24(%r8), %xmm11
    movsd   %xmm11, UL_OFF+24(%rsp)      /* UL[3] */
    movsd   %xmm0, %xmm11
    mulsd   %xmm6, %xmm11
    mulsd   $0.5, %xmm11
    addsd   48(%r8), %xmm11
    movsd   %xmm11, UL_OFF+32(%rsp)      /* UL[4] */

    /* Build UR */
    movsd   %xmm3, UR_OFF(%rsp)          /* UR[0] */
    movsd   %xmm3, %xmm11
    mulsd   8(%r9), %xmm11
    movsd   %xmm11, UR_OFF+8(%rsp)       /* UR[1] */
    movsd   %xmm3, %xmm11
    mulsd   16(%r9), %xmm11
    movsd   %xmm11, UR_OFF+16(%rsp)      /* UR[2] */
    movsd   %xmm3, %xmm11
    mulsd   24(%r9), %xmm11
    movsd   %xmm11, UR_OFF+24(%rsp)      /* UR[3] */
    movsd   %xmm3, %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   $0.5, %xmm11
    addsd   48(%r9), %xmm11
    movsd   %xmm11, UR_OFF+32(%rsp)      /* UR[4] */

    /* Build FL */
    movsd   %xmm0, %xmm11
    mulsd   %xmm1, %xmm11                /* rL*uL */
    movsd   %xmm11, FL_OFF(%rsp)         /* FL[0] */
    movsd   %xmm11, %xmm12
    mulsd   %xmm1, %xmm12
    addsd   %xmm2, %xmm12                /* FL[1] */
    movsd   %xmm12, FL_OFF+8(%rsp)
    movsd   %xmm11, %xmm12
    mulsd   16(%r8), %xmm12
    movsd   %xmm12, FL_OFF+16(%rsp)      /* FL[2] */
    movsd   %xmm11, %xmm12
    mulsd   24(%r8), %xmm12
    movsd   %xmm12, FL_OFF+24(%rsp)      /* FL[3] */
    movsd   UL_OFF+32(%rsp), %xmm12
    addsd   %xmm2, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm12, FL_OFF+32(%rsp)      /* FL[4] */

    /* Build FR */
    movsd   %xmm3, %xmm11
    mulsd   %xmm4, %xmm11                /* rR*uR */
    movsd   %xmm11, FR_OFF(%rsp)         /* FR[0] */
    movsd   %xmm11, %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm5, %xmm12                /* FR[1] */
    movsd   %xmm12, FR_OFF+8(%rsp)
    movsd   %xmm11, %xmm12
    mulsd   16(%r9), %xmm12
    movsd   %xmm12, FR_OFF+16(%rsp)      /* FR[2] */
    movsd   %xmm11, %xmm12
    mulsd   24(%r9), %xmm12
    movsd   %xmm12, FR_OFF+24(%rsp)      /* FR[3] */
    movsd   UR_OFF+32(%rsp), %xmm12
    addsd   %xmm5, %xmm12
    mulsd   %xmm4, %xmm12
    movsd   %xmm12, FR_OFF+32(%rsp)      /* FR[4] */

    /* Hybrid check */
    testq   %rbx, %rbx
    jz      .Lnot_hybrid

    movq    (%r15,%r11,8), %rax
    movq    8(%r15,%r11,8), %rdx
    orq     %rdx, %rax
    testq   %rax, %rax
    jz      .Lnot_hybrid

    /* Hybrid: check SL > 0 */
    xorpd   %xmm0, %xmm0
    cmpltsd %xmm0, %xmm8         /* SL > 0? */
    movmskpd %xmm8, %eax
    testl   %eax, %eax
    jnz     .Luse_FL

    /* SR < 0? */
    cmpltsd %xmm0, %xmm10
    movmskpd %xmm10, %eax
    testl   %eax, %eax
    jnz     .Luse_FR

    /* Hybrid: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   %xmm10, %xmm0
    subsd   %xmm8, %xmm0         /* SR - SL */
    movsd   %xmm0, -32(%rbp)     /* denominator */

    xorl    %eax, %eax
.Lhybrid_loop:
    movsd   FL_OFF(%rsp,%rax), %xmm1
    movsd   FR_OFF(%rsp,%rax), %xmm2
    movsd   UR_OFF(%rsp,%rax), %xmm3
    movsd   UL_OFF(%rsp,%rax), %xmm4

    movsd   -24(%rbp), %xmm5     /* SR */
    mulsd   %xmm1, %xmm5         /* SR*FL */
    movsd   -16(%rbp), %xmm6     /* SL */
    mulsd   %xmm2, %xmm6         /* SL*FR */
    subsd   %xmm6, %xmm5         /* SR*FL - SL*FR */
    movsd   -24(%rbp), %xmm6
    mulsd   -16(%rbp), %xmm6     /* SR*SL */
    subsd   %xmm4, %xmm3         /* UR-UL */
    mulsd   %xmm3, %xmm6         /* SR*SL*(UR-UL) */
    addsd   %xmm6, %xmm5
    divsd   -32(%rbp), %xmm5
    movsd   %xmm5, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jl      .Lhybrid_loop
    jmp     .Lnext

.Luse_FL:
    movups  FL_OFF(%rsp), %xmm0
    movups  %xmm0, (%rcx)
    movsd   FL_OFF+32(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Luse_FR:
    movups  FR_OFF(%rsp), %xmm0
    movups  %xmm0, (%rcx)
    movsd   FR_OFF+32(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lnot_hybrid:
    /* Check SL >= 0 */
    xorpd   %xmm0, %xmm0
    cmpnltsd %xmm0, %xmm8         /* SL >= 0 */
    movmskpd %xmm8, %eax
    testl   %eax, %eax
    jnz     .Luse_FL

    /* Compute qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) /
                   (rR*(SR-uR) - rL*(SL-uL)) */

    /* Numerator */
    movsd   %xmm3, %xmm0          /* rR */
    mulsd   8(%r9), %xmm0         /* rR*uR */
    movsd   -24(%rbp), %xmm1      /* SR */
    subsd   8(%r9), %xmm1         /* SR-uR */
    mulsd   %xmm1, %xmm0          /* rR*uR*(SR-uR) */
    movsd   %xmm0, -40(%rbp)      /* num term1 */

    movsd   %xmm0, %xmm6          /* accumulator */

    /* term2 = rL*uL*(SL-uL) */
    movsd   %xmm0, %xmm7
    movsd   %xmm0, %xmm8
    movsd   %xmm0, %xmm9

    /* actually compute properly: */
    movsd   %xmm0, %xmm14         /* save */

    movsd   %xmm0, %xmm13

    /* Compute term2 */
    movsd   %xmm0, %xmm4
    movsd   8(%r8), %xmm5         /* uL */
    movsd   -16(%rbp), %xmm6      /* SL */
    subsd   8(%r8), %xmm6         /* SL-uL */
    mulsd   %xmm6, %xmm5          /* uL*(SL-uL) */
    mulsd   %xmm4, %xmm5          /* rL*uL*(SL-uL) */
    movsd   %xmm5, -48(%rbp)      /* term2 */

    /* numerator accumulator */
    movsd   -40(%rbp), %xmm0
    subsd   -48(%rbp), %xmm0
    addsd   %xmm2, %xmm0          /* + pL */
    subsd   %xmm5, %xmm0          /* - pR */
    movsd   %xmm0, -56(%rbp)      /* numerator */

    /* Denominator */
    movsd   %xmm3, %xmm0          /* rR */
    movsd   -24(%rbp), %xmm1
    subsd   8(%r9), %xmm1         /* SR-uR */
    mulsd   %xmm1, %xmm0          /* rR*(SR-uR) */
    movsd   %xmm0, -64(%rbp)

    movsd   %xmm0, %xmm6

    movsd   %xmm0, %xmm7

    movsd   %xmm0, %xmm8

    /* compute rL*(SL-uL) */
    movsd   %xmm0, %xmm9
    movsd   %xmm0, %xmm10

    movsd   %xmm0, %xmm11

    /* properly:
       denom = rR*(SR-uR) - rL*(SL-uL) */
    movsd   %xmm0, %xmm12
    movsd   %xmm0, %xmm13

    /* Actually compute denominator */
    movsd   %xmm3, %xmm0
    movsd   -24(%rbp), %xmm1
    subsd   8(%r9), %xmm1
    mulsd   %xmm1, %xmm0          /* rR*(SR-uR) */
    movsd   %xmm0, -64(%rbp)

    movsd   %xmm0, %xmm8

    /* rL*(SL-uL) */
    movsd   %xmm0, %xmm9
    movsd   %xmm0, %xmm10

    movsd   %xmm0, %xmm11

    movsd   %xmm0, %xmm12
    movsd   %xmm0, %xmm13

    /* Compute rL*(SL-uL) */
    movsd   %xmm0, %xmm14
    movsd   %xmm0, %xmm15

    movsd   %xmm0, %xmm1
    movsd   %xmm0, %xmm2

    /* We need to actually use the right registers. Let me restart the computation cleanly. */

    /* Compute qs step by step, storing intermediates in memory: */

    /* term1 = rR * uR * (SR - uR) */
    movsd   %xmm3, %xmm0
    mulsd   8(%r9), %xmm0
    movsd   -24(%rbp), %xmm1
    subsd   8(%r9), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -40(%rbp)     /* term1 */

    /* term2 = rL * uL * (SL - uL) */
    movsd   %xmm0, %xmm1
    movsd   %xmm0, %xmm2

    /* compute term2 */
    movsd   %xmm0, %xmm4          /* rL */
    movsd   8(%r8), %xmm5         /* uL */
    movsd   -16(%rbp), %xmm6      /* SL */
    subsd   8(%r8), %xmm6         /* SL-uL */
    mulsd   %xmm6, %xmm5          /* uL*(SL-uL) */
    mulsd   %xmm4, %xmm5          /* rL*uL*(SL-uL) */
    movsd   %xmm5, -48(%rbp)     /* term2 */

    /* numerator = term1 - term2 + pL - pR */
    movsd   -40(%rbp), %xmm0
    subsd   -48(%rbp), %xmm0
    addsd   %xmm2, %xmm0          /* + pL (but xmm2 is overwritten; we stored pL earlier) */
    /* We need pL and pR. We have pL in xmm2 (from load), but we've overwritten it.
       We'll reload pL and pR from the state arrays. */
    movsd   32(%r8), %xmm1        /* pL */
    movsd   32(%r9), %xmm2        /* pR */
    addsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm0
    movsd   %xmm0, -56(%rbp)     /* numerator */

    /* denominator = rR*(SR-uR) - rL*(SL-uL) */
    movsd   %xmm3, %xmm0          /* rR */
    movsd   -24(%rbp), %xmm1
    subsd   8(%r9), %xmm1
    mulsd   %xmm1, %xmm0          /* rR*(SR-uR) */
    movsd   %xmm0, -64(%rbp)

    movsd   %xmm0, %xmm8

    /* rL*(SL-uL) */
    movsd   %xmm0, %xmm9
    movsd   %xmm0, %xmm10

    /* compute correctly: */
    movsd   %xmm0, %xmm11
    movsd   %xmm0, %xmm12

    /* rL*(SL-uL) */
    movsd   %xmm0, %xmm13
    movsd   %xmm0, %xmm14

    /* The above is still messy. We'll just compute it step by step in memory: */

    /* denom part1 = rR*(SR-uR) */
    movsd   %xmm3, %xmm0
    movsd   -24(%rbp), %xmm1
    subsd   8(%r9), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -64(%rbp)     /* part1 */

    /* denom part2 = rL*(SL-uL) */
    movsd   %xmm0, %xmm1
    movsd   %xmm0, %xmm2

    movsd   %xmm0, %xmm3

    /* part2 */
    movsd   %xmm0, %xmm4
    movsd   %xmm0, %xmm5

    /* compute part2 */
    movsd   %xmm0, %xmm6
    movsd   %xmm0, %xmm7

    /* Actually: rL*(SL-uL) */
    movsd   %xmm0, %xmm8          /* rL */
    movsd   -16(%rbp), %xmm9      /* SL */
    subsd   8(%r8), %xmm9         /* SL-uL */
    mulsd   %xmm9, %xmm8          /* rL*(SL-uL) */
    movsd   %xmm8, -72(%rbp)      /* part2 */

    /* denominator = part1 - part2 */
    movsd   -64(%rbp), %xmm0
    subsd   -72(%rbp), %xmm0
    movsd   %xmm0, -80(%rbp)      /* denominator */

    /* qs = numerator / denominator */
    movsd   -56(%rbp), %xmm0
    divsd   -80(%rbp), %xmm0
    movsd   %xmm0, -88(%rbp)      /* qs */

    /* Compute ps = rL * nL * (qs - uL) + pL */
    movsd   -16(%rbp), %xmm1      /* SL */
    movsd   8(%r8), %xmm2         /* uL */
    subsd   %xmm2, %xmm1          /* SL - uL = nL */
    movsd   -88(%rbp), %xmm3      /* qs */
    subsd   %xmm2, %xmm3          /* qs - uL */
    mulsd   %xmm1, %xmm3          /* nL * (qs-uL) */
    mulsd   %xmm0, %xmm3          /* rL * ... (but xmm0 is qs, need rL) */
    /* reload rL */
    movsd   (%r8), %xmm0
    mulsd   %xmm1, %xmm3          /* rL * nL * (qs-uL) */
    addsd   32(%r8), %xmm3        /* + pL */
    movsd   %xmm3, -96(%rbp)      /* ps */

    /* Now decide between the three cases based on qs and SR */
    movsd   -88(%rbp), %xmm0      /* qs */
    xorpd   %xmm1, %xmm1
    cmpnltsd %xmm1, %xmm0         /* qs >= 0? */
    movmskpd %xmm0, %eax
    testl   %eax, %eax
    jnz     .Lcase_qs_pos

    /* Check SR >= 0 */
    movsd   -24(%rbp), %xmm0      /* SR */
    cmpnltsd %xmm1, %xmm0         /* SR >= 0? */
    movmskpd %xmm0, %eax
    testl   %eax, %eax
    jnz     .Lcase_qs_neg_SR_pos

    /* SR < 0: F = FR */
    movups  FR_OFF(%rsp), %xmm0
    movups  %xmm0, (%rcx)
    movsd   FR_OFF+32(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lcase_qs_pos:
    /* S = SL, U = UL, FF = FL */
    movsd   -16(%rbp), %xmm0      /* S = SL */
    movsd   %xmm0, -104(%rbp)     /* store S */
    /* US[0] = UL[0]*nL/dL */
    movsd   -16(%rbp), %xmm1      /* SL */
    subsd   8(%r8), %xmm1         /* nL = SL-uL */
    movsd   -16(%rbp), %xmm2
    subsd   -88(%rbp), %xmm2      /* dL = SL-qs */
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3          /* nL/dL */
    movsd   UL_OFF(%rsp), %xmm4   /* UL[0] */
    mulsd   %xmm3, %xmm4          /* US[0] */
    movsd   %xmm4, US_OFF(%rsp)
    /* US[1] = US[0]*qs */
    mulsd   -88(%rbp), %xmm4
    movsd   %xmm4, US_OFF+8(%rsp)
    /* US[2] = UL[2]*nL/dL */
    movsd   UL_OFF+16(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF+16(%rsp)
    /* US[3] = UL[3]*nL/dL */
    movsd   UL_OFF+24(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF+24(%rsp)
    /* US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL */
    movsd   UL_OFF+32(%rsp), %xmm4
    mulsd   %xmm3, %xmm4          /* UL[4]*nL/dL */
    movsd   -96(%rbp), %xmm5      /* ps */
    mulsd   -88(%rbp), %xmm5      /* ps*qs */
    movsd   32(%r8), %xmm6        /* pL */
    mulsd   8(%r8), %xmm6         /* pL*uL */
    subsd   %xmm6, %xmm5          /* ps*qs - pL*uL */
    divsd   %xmm2, %xmm5          /* /dL */
    addsd   %xmm5, %xmm4
    movsd   %xmm4, US_OFF+32(%rsp)

    /* F = FF + S*(US - U) */
    movsd   -104(%rbp), %xmm0     /* S */
    xorl    %eax, %eax
.Lcase_qs_pos_loop:
    movsd   FL_OFF(%rsp,%rax), %xmm1    /* FF */
    movsd   US_OFF(%rsp,%rax), %xmm2     /* US */
    movsd   UL_OFF(%rsp,%rax), %xmm3     /* U */
    subsd   %xmm3, %xmm2                  /* US-U */
    mulsd   %xmm0, %xmm2                  /* S*(US-U) */
    addsd   %xmm2, %xmm1                  /* FF + ... */
    movsd   %xmm1, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jl      .Lcase_qs_pos_loop
    jmp     .Lnext

.Lcase_qs_neg_SR_pos:
    /* S = SR, U = UR, FF = FR */
    movsd   -24(%rbp), %xmm0      /* S = SR */
    movsd   %xmm0, -104(%rbp)
    /* US[0] = UR[0]*nR/dR */
    movsd   -24(%rbp), %xmm1      /* SR */
    subsd   8(%r9), %xmm1         /* nR = SR-uR */
    movsd   -24(%rbp), %xmm2
    subsd   -88(%rbp), %xmm2      /* dR = SR-qs */
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3          /* nR/dR */
    movsd   UR_OFF(%rsp), %xmm4
    mulsd   %xmm3, %xmm4          /* US[0] */
    movsd   %xmm4, US_OFF(%rsp)
    mulsd   -88(%rbp), %xmm4
    movsd   %xmm4, US_OFF+8(%rsp)
    movsd   UR_OFF+16(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF+16(%rsp)
    movsd   UR_OFF+24(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, US_OFF+24(%rsp)
    movsd   UR_OFF+32(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   -96(%rbp), %xmm5      /* ps */
    mulsd   -88(%rbp), %xmm5      /* ps*qs */
    movsd   32(%r9), %xmm6        /* pR */
    mulsd   8(%r9), %xmm6         /* pR*uR */
    subsd   %xmm6, %xmm5
    divsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, US_OFF+32(%rsp)

    /* F = FF + S*(US - U) */
    movsd   -104(%rbp), %xmm0
    xorl    %eax, %eax
.Lcase_qs_neg_SR_pos_loop:
    movsd   FR_OFF(%rsp,%rax), %xmm1
    movsd   US_OFF(%rsp,%rax), %xmm2
    movsd   UR_OFF(%rsp,%rax), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jl      .Lcase_qs_neg_SR_pos_loop
    jmp     .Lnext

.Lnext:
    incq    %r11
    cmpq    %r12, %r11
    jle     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret
    .size spark_riemann, .-spark_riemann
