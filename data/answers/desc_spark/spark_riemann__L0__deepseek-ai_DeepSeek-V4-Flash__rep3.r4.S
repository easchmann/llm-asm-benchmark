    .text
    .globl spark_riemann

/* spark_riemann:
   rdi = n
   rsi = qm
   rdx = qp
   rcx = shock
   r8  = hybrid
   xmm0 = tiny
   r9  = flux
*/

spark_riemann:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $272, %rsp          /* enough stack space */

    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* qm */
    movq    %rdx, %r14          /* qp */
    movq    %rcx, %r15          /* shock */
    movq    %r8, %rbx           /* hybrid */
    movsd   %xmm0, 8(%rsp)      /* tiny */
    movq    %r9, 16(%rsp)       /* flux */

    movq    $0, 24(%rsp)        /* f = 0 */

.Lloop_f:
    movq    24(%rsp), %rax
    cmpq    %r12, %rax
    jg      .Lend_loop

    /* L = qp + 7*f */
    movq    24(%rsp), %rax
    imulq   $56, %rax, %rax
    leaq    (%r14,%rax), %r8   /* L pointer */
    movq    %r8, 32(%rsp)

    /* R = qm + 7*(f+1) */
    movq    24(%rsp), %rax
    incq    %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r9   /* R pointer */
    movq    %r9, 40(%rsp)

    /* Load L values */
    movsd   0(%r8), %xmm1      /* rL */
    movsd   8(%r8), %xmm2      /* uL */
    movsd   16(%r8), %xmm3     /* vL_y */
    movsd   24(%r8), %xmm4     /* vL_z */
    movsd   32(%r8), %xmm5     /* pL */
    movsd   40(%r8), %xmm6     /* gamma L */
    movsd   48(%r8), %xmm7     /* eL */

    /* Load R values */
    movsd   0(%r9), %xmm8      /* rR */
    movsd   8(%r9), %xmm9      /* uR */
    movsd   16(%r9), %xmm10    /* vR_y */
    movsd   24(%r9), %xmm11    /* vR_z */
    movsd   32(%r9), %xmm12    /* pR */
    movsd   40(%r9), %xmm13    /* gamma R */
    movsd   48(%r9), %xmm14    /* eR */

    /* Store qm/qp scalar values */
    movsd   %xmm1, 48(%rsp)    /* rL */
    movsd   %xmm2, 56(%rsp)    /* uL */
    movsd   %xmm3, 64(%rsp)    /* vL_y */
    movsd   %xmm4, 72(%rsp)    /* vL_z */
    movsd   %xmm5, 80(%rsp)    /* pL */
    movsd   %xmm8, 88(%rsp)    /* rR */
    movsd   %xmm9, 96(%rsp)    /* uR */
    movsd   %xmm10, 104(%rsp)  /* vR_y */
    movsd   %xmm11, 112(%rsp)  /* vR_z */
    movsd   %xmm12, 120(%rsp)  /* pR */

    /* Check tiny conditions - need positive values less than tiny */
    movsd   8(%rsp), %xmm15
    xorps   %xmm0, %xmm0

    movsd   48(%rsp), %xmm1
    ucomisd %xmm0, %xmm1       /* rL > 0? */
    jbe     .Lzero_flux
    ucomisd %xmm15, %xmm1      /* rL < tiny? */
    jb      .Lzero_flux

    movsd   88(%rsp), %xmm1
    ucomisd %xmm0, %xmm1       /* rR > 0? */
    jbe     .Lzero_flux
    ucomisd %xmm15, %xmm1      /* rR < tiny? */
    jb      .Lzero_flux

    movsd   80(%rsp), %xmm1
    ucomisd %xmm0, %xmm1       /* pL > 0? */
    jbe     .Lzero_flux
    ucomisd %xmm15, %xmm1      /* pL < tiny? */
    jb      .Lzero_flux

    movsd   120(%rsp), %xmm1
    ucomisd %xmm0, %xmm1       /* pR > 0? */
    jbe     .Lzero_flux
    ucomisd %xmm15, %xmm1      /* pR < tiny? */
    jb      .Lzero_flux

    /* Compute cL = sqrt(gammaL * pL / rL) */
    movsd   %xmm6, %xmm0
    mulsd   %xmm5, %xmm0
    divsd   %xmm1, %xmm0       /* wait, %xmm1 is pR now. Need rL from 48(%rsp) */
    movsd   48(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm1       /* cL in xmm1 */

    /* Compute cR = sqrt(gammaR * pR / rR) */
    movsd   %xmm13, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   88(%rsp), %xmm2
    divsd   %xmm2, %xmm0
    sqrtsd  %xmm0, %xmm0       /* cR in xmm0 */

    /* Compute SL = min(uL-cL, uR-cR) */
    movsd   56(%rsp), %xmm2    /* uL */
    movsd   96(%rsp), %xmm3    /* uR */
    movapd  %xmm2, %xmm4
    subsd   %xmm1, %xmm4       /* uL - cL */
    movapd  %xmm3, %xmm5
    subsd   %xmm0, %xmm5       /* uR - cR */
    minsd   %xmm4, %xmm5
    movsd   %xmm5, 128(%rsp)   /* SL */

    /* Compute SR = max(uL+cL, uR+cR) */
    movapd  %xmm2, %xmm4
    addsd   %xmm1, %xmm4       /* uL + cL */
    movapd  %xmm3, %xmm5
    addsd   %xmm0, %xmm5       /* uR + cR */
    maxsd   %xmm4, %xmm5
    movsd   %xmm5, 136(%rsp)   /* SR */

    /* Compute u2L = uL^2 + vL_y^2 + vL_z^2 */
    movsd   56(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)   /* u2L */

    /* Compute u2R */
    movsd   96(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   104(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    movsd   112(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 152(%rsp)   /* u2R */

    /* Compute UL[0..4] */
    movsd   48(%rsp), %xmm0    /* rL */
    movsd   %xmm0, 160(%rsp)   /* UL[0] */
    mulsd   56(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)   /* UL[1] = rL*uL */
    movsd   48(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    movsd   %xmm1, 176(%rsp)   /* UL[2] */
    movsd   48(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    movsd   %xmm1, 184(%rsp)   /* UL[3] */
    movsd   48(%rsp), %xmm1
    mulsd   144(%rsp), %xmm1
    mulsd   .Lhalf(%rip), %xmm1
    addsd   %xmm7, %xmm1
    movsd   %xmm1, 192(%rsp)   /* UL[4] */

    /* Compute UR[0..4] */
    movsd   88(%rsp), %xmm0    /* rR */
    movsd   %xmm0, 200(%rsp)   /* UR[0] */
    mulsd   96(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)   /* UR[1] */
    movsd   88(%rsp), %xmm1
    mulsd   104(%rsp), %xmm1
    movsd   %xmm1, 216(%rsp)   /* UR[2] */
    movsd   88(%rsp), %xmm1
    mulsd   112(%rsp), %xmm1
    movsd   %xmm1, 224(%rsp)   /* UR[3] */
    movsd   152(%rsp), %xmm1
    mulsd   88(%rsp), %xmm1
    mulsd   .Lhalf(%rip), %xmm1
    addsd   %xmm14, %xmm1
    movsd   %xmm1, 232(%rsp)   /* UR[4] */

    /* Compute FL[0..4] */
    movsd   48(%rsp), %xmm0    /* rL */
    mulsd   56(%rsp), %xmm0    /* rL*uL */
    movsd   %xmm0, 240(%rsp)   /* FL[0] */
    mulsd   56(%rsp), %xmm0
    addsd   80(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)   /* FL[1] */
    movsd   240(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)   /* FL[2] */
    movsd   240(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)   /* FL[3] */
    movsd   192(%rsp), %xmm0
    addsd   80(%rsp), %xmm0
    mulsd   56(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)   /* FL[4] */

    /* Compute FR[0..4] */
    movsd   88(%rsp), %xmm0    /* rR */
    mulsd   96(%rsp), %xmm0    /* rR*uR */
    movsd   %xmm0, 280(%rsp)   /* FR[0] */
    mulsd   96(%rsp), %xmm0
    addsd   120(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)   /* FR[1] */
    movsd   280(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)   /* FR[2] */
    movsd   280(%rsp), %xmm0
    mulsd   112(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)   /* FR[3] */
    movsd   232(%rsp), %xmm0
    addsd   120(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    movsd   %xmm0, 312(%rsp)   /* FR[4] */

    /* Check hybrid && shock */
    testq   %rbx, %rbx
    je      .Lno_hybrid

    movq    24(%rsp), %rax
    movq    (%r15,%rax,8), %rcx
    testq   %rcx, %rcx
    jne     .Lhybrid_path
    movq    8(%r15,%rax,8), %rcx
    testq   %rcx, %rcx
    jne     .Lhybrid_path
    jmp     .Lno_hybrid

.Lhybrid_path:
    movsd   128(%rsp), %xmm0   /* SL */
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Luse_FL_hybrid

    movsd   136(%rsp), %xmm0   /* SR */
    ucomisd %xmm1, %xmm0
    ja      .Luse_FR_hybrid

    /* Blend formula */
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi

    movsd   136(%rsp), %xmm0   /* SR */
    movsd   128(%rsp), %xmm1   /* SL */
    movapd  %xmm0, %xmm6
    subsd   %xmm1, %xmm6       /* SR - SL */

    /* component 0 */
    movapd  %xmm0, %xmm2
    mulsd   240(%rsp), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   280(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   200(%rsp), %xmm4
    subsd   160(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm6, %xmm2
    movsd   %xmm2, (%rdi)

    /* component 1 */
    movapd  %xmm0, %xmm2
    mulsd   248(%rsp), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   288(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   208(%rsp), %xmm4
    subsd   168(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm6, %xmm2
    movsd   %xmm2, 8(%rdi)

    /* component 2 */
    movapd  %xmm0, %xmm2
    mulsd   256(%rsp), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   296(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   216(%rsp), %xmm4
    subsd   176(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm6, %xmm2
    movsd   %xmm2, 16(%rdi)

    /* component 3 */
    movapd  %xmm0, %xmm2
    mulsd   264(%rsp), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   304(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   224(%rsp), %xmm4
    subsd   184(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm6, %xmm2
    movsd   %xmm2, 24(%rdi)

    /* component 4 */
    movapd  %xmm0, %xmm2
    mulsd   272(%rsp), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   312(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   232(%rsp), %xmm4
    subsd   192(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm6, %xmm2
    movsd   %xmm2, 32(%rdi)

    jmp     .Lcontinue

.Luse_FL_hybrid:
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lcontinue

.Luse_FR_hybrid:
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lcontinue

.Lno_hybrid:
    movsd   128(%rsp), %xmm0   /* SL */
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .LSL_negative

    /* SL >= 0 -> use FL */
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lcontinue

.LSL_negative:
    /* Compute qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
                    / (rR*(SR-uR) - rL*(SL-uL)) */
    movsd   136(%rsp), %xmm0   /* SR */
    subsd   96(%rsp), %xmm0    /* SR-uR */
    movsd   88(%rsp), %xmm1    /* rR */
    mulsd   %xmm1, %xmm0
    movsd   96(%rsp), %xmm2    /* uR */
    mulsd   %xmm2, %xmm0       /* rR*uR*(SR-uR) */
    movsd   128(%rsp), %xmm1   /* SL */
    subsd   56(%rsp), %xmm1    /* SL-uL */
    movsd   48(%rsp), %xmm2    /* rL */
    mulsd   %xmm2, %xmm1
    movsd   56(%rsp), %xmm3    /* uL */
    mulsd   %xmm3, %xmm1       /* rL*uL*(SL-uL) */
    subsd   %xmm1, %xmm0
    addsd   80(%rsp), %xmm0    /* + pL */
    subsd   120(%rsp), %xmm0   /* - pR */

    /* denominator */
    movsd   136(%rsp), %xmm1
    subsd   96(%rsp), %xmm1
    mulsd   88(%rsp), %xmm1
    movsd   128(%rsp), %xmm2
    subsd   56(%rsp), %xmm2
    mulsd   48(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsp)   /* qs */

    /* Compute ps = rL*(SL-uL)*(qs-uL) + pL */
    movsd   128(%rsp), %xmm0
    subsd   56(%rsp), %xmm0
    mulsd   48(%rsp), %xmm0
    movsd   320(%rsp), %xmm1
    subsd   56(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   80(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)   /* ps */

    /* Check qs >= 0 */
    movsd   320(%rsp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lqs_negative

    /* qs >= 0: use SL, UL, FL */
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)   /* S = SL */

    /* nL/dL = (SL-uL)/(SL-qs) */
    movsd   128(%rsp), %xmm0
    subsd   56(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    subsd   320(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 344(%rsp)   /* nL/dL */

    movq    16(%rsp), %rdi
    movq    24(%rsp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi

    /* US[0] = UL[0]*nL/dL */
    movsd   160(%rsp), %xmm0
    mulsd   344(%rsp), %xmm0
    movsd   %xmm0, (%rdi)
    /* US[1] = US[0]*qs */
    mulsd   320(%rsp), %xmm0
    movsd   %xmm0, 8(%rdi)
    /* US[2] */
    movsd   176(%rsp), %xmm0
    mulsd   344(%rsp), %xmm0
    movsd   %xmm0, 16(%rdi)
    /* US[3] */
    movsd   184(%rsp), %xmm0
    mulsd   344(%rsp), %xmm0
    movsd   %xmm0, 24(%rdi)
    /* US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL */
    movsd   192(%rsp), %xmm0
    mulsd   344(%rsp), %xmm0
    movsd   328(%rsp), %xmm1
    mulsd   320(%rsp), %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   56(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   128(%rsp), %xmm2
    subsd   320(%rsp), %xmm2
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)

    /* F = FL + S*(US-UL) */
    movsd   240(%rsp), %xmm0
    movsd   (%rdi), %xmm1
    subsd   160(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)

    movsd   248(%rsp), %xmm0
    movsd   8(%rdi), %xmm1
    subsd   168(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rdi)

    movsd   256(%rsp), %xmm0
    movsd   16(%rdi), %xmm1
    subsd   176(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rdi)

    movsd   264(%rsp), %xmm0
    movsd   24(%rdi), %xmm1
    subsd   184(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rdi)

    movsd   272(%rsp), %xmm0
    movsd   32(%rdi), %xmm1
    subsd   192(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)

    jmp     .Lcontinue

.Lqs_negative:
    /* Check SR >= 0 */
    movsd   136(%rsp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Luse_FR_final

    /* SR >= 0: use SR, UR, FR */
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)   /* S = SR */

    /* nR/dR = (SR-uR)/(SR-qs) */
    movsd   136(%rsp), %xmm0
    subsd   96(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    subsd   320(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 344(%rsp)   /* nR/dR */

    movq    16(%rsp), %rdi
    movq    24(%rsp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi

    /* US[0] */
    movsd   200(%rsp), %xmm0
    mulsd   344(%rsp), %xmm0
    movsd   %xmm0, (%rdi)
    /* US[1] */
    mulsd   320(%rsp), %xmm0
    movsd   %xmm0, 8(%rdi)
    /* US[2] */
    movsd   216(%rsp), %xmm0
    mulsd   344(%rsp), %xmm0
    movsd   %xmm0, 16(%rdi)
    /* US[3] */
    movsd   224(%rsp), %xmm0
    mulsd   344(%rsp), %xmm0
    movsd   %xmm0, 24(%rdi)
    /* US[4] */
    movsd   232(%rsp), %xmm0
    mulsd   344(%rsp), %xmm0
    movsd   328(%rsp), %xmm1
    mulsd   320(%rsp), %xmm1
    movsd   120(%rsp), %xmm2
    mulsd   96(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   136(%rsp), %xmm2
    subsd   320(%rsp), %xmm2
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)

    /* F = FR + S*(US-UR) */
    movsd   280(%rsp), %xmm0
    movsd   (%rdi), %xmm1
    subsd   200(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)

    movsd   288(%rsp), %xmm0
    movsd   8(%rdi), %xmm1
    subsd   208(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rdi)

    movsd   296(%rsp), %xmm0
    movsd   16(%rdi), %xmm1
    subsd   216(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rdi)

    movsd   304(%rsp), %xmm0
    movsd   24(%rdi), %xmm1
    subsd   224(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rdi)

    movsd   312(%rsp), %xmm0
    movsd   32(%rdi), %xmm1
    subsd   232(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)

    jmp     .Lcontinue

.Luse_FR_final:
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lcontinue

.Lzero_flux:
    movq    16(%rsp), %rdi
    movq    24(%rsp), %rax
    imulq   $40, %rax, %rax
    addq    %rax, %rdi
    xorps   %xmm0, %xmm0
    movups  %xmm0, (%rdi)
    movups  %xmm0, 16(%rdi)
    movl    $0, 32(%rdi)

.Lcontinue:
    incq    24(%rsp)
    jmp     .Lloop_f

.Lend_loop:
    addq    $272, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lhalf:
    .double 0.5
