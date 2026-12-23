    .text
    .globl spark_riemann
    .type spark_riemann, @function

// void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
//                    long hybrid, double tiny, double *flux);
// Arguments:
//   rdi = n
//   rsi = qm
//   rdx = qp
//   rcx = shock
//   r8  = hybrid
//   xmm0 = tiny
//   r9  = flux

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $160, %rsp

    // Register usage:
    // rdi = n
    // rsi = qm
    // rdx = qp
    // rcx = shock
    // r8  = hybrid
    // xmm0 = tiny (keep in xmm13)
    // r9  = flux
    // r10 = face loop counter (f)
    // r11 = temporary
    // r12 = shock[f]
    // r13 = &qm[7*f] (right state)
    // r14 = &qp[7*f] (left state)
    // r15 = temporary

    movsd   %xmm0, %xmm13           // tiny
    xorpd   %xmm14, %xmm14          // zero

    xorl    %r10d, %r10d            // f = 0

.Lface_loop:
    cmpq    %rdi, %r10
    jg      .Ldone

    // Compute offset 7*f
    movq    %r10, %r11
    imulq   $7, %r11, %r11
    leaq    (%rdx,%r11,8), %r14     // r14 = &qp[7*f] (left state)
    leaq    (%rsi,%r11,8), %r13     // r13 = &qm[7*f] (right state)

    // Load shock flags: shock[f] and shock[f+1]
    movq    %r10, %r11
    movq    (%rcx,%r11,8), %r12     // shock[f] (cell f-1)
    movq    8(%rcx,%r11,8), %r15    // shock[f+1] (cell f)

    // Check densities and pressures < tiny
    movsd   0(%r14), %xmm1          // rhoL
    movsd   4(%r14), %xmm2          // pL
    movsd   0(%r13), %xmm3          // rhoR
    movsd   4(%r13), %xmm4          // pR

    ucomisd %xmm13, %xmm1
    jb      .Lzero_flux
    ucomisd %xmm13, %xmm2
    jb      .Lzero_flux
    ucomisd %xmm13, %xmm3
    jb      .Lzero_flux
    ucomisd %xmm13, %xmm4
    jb      .Lzero_flux

    // ---- Compute left state ----
    movsd   0(%r14), %xmm1          // rhoL
    movsd   8(%r14), %xmm2          // uL
    movsd   16(%r14), %xmm3         // vL
    movsd   24(%r14), %xmm4         // wL
    movsd   32(%r14), %xmm5         // pL
    movsd   40(%r14), %xmm6         // gammaL
    movsd   48(%r14), %xmm7         // intE L

    // cL = sqrt(gamma*p/rho)
    mulsd   %xmm5, %xmm6
    divsd   %xmm1, %xmm6
    sqrtsd  %xmm6, %xmm8            // cL

    // EL = 0.5*rho*(u^2+v^2+w^2) + intE
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9            // u^2
    movsd   %xmm3, %xmm10
    mulsd   %xmm3, %xmm10           // v^2
    addsd   %xmm10, %xmm9
    movsd   %xmm4, %xmm10
    mulsd   %xmm4, %xmm10           // w^2
    addsd   %xmm10, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   %xmm14, %xmm9           // 0.5*
    addsd   %xmm7, %xmm9            // + intE = EL
    movsd   %xmm9, -8(%rbp)         // save EL

    // ---- Compute right state ----
    movsd   0(%r13), %xmm1          // rhoR
    movsd   8(%r13), %xmm2          // uR
    movsd   16(%r13), %xmm3         // vR
    movsd   24(%r13), %xmm4         // wR
    movsd   32(%r13), %xmm5         // pR
    movsd   40(%r13), %xmm6         // gammaR
    movsd   48(%r13), %xmm7         // intE R

    // cR
    mulsd   %xmm5, %xmm6
    divsd   %xmm1, %xmm6
    sqrtsd  %xmm6, %xmm10           // cR

    // ER
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm3, %xmm11
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm9
    movsd   %xmm4, %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   %xmm14, %xmm9
    addsd   %xmm7, %xmm9            // ER
    movsd   %xmm9, -16(%rbp)        // save ER

    // ---- Compute SL = min(uL-cL, uR-cR) ----
    movsd   8(%r14), %xmm11         // uL
    subsd   %xmm8, %xmm11           // uL-cL
    movsd   8(%r13), %xmm12         // uR
    subsd   %xmm10, %xmm12          // uR-cR
    minsd   %xmm12, %xmm11          // SL
    movsd   %xmm11, -24(%rbp)       // save SL

    // ---- Compute SR = max(uL+cL, uR+cR) ----
    movsd   8(%r14), %xmm12
    addsd   %xmm8, %xmm12           // uL+cL
    movsd   8(%r13), %xmm15
    addsd   %xmm10, %xmm15          // uR+cR
    maxsd   %xmm15, %xmm12          // SR
    movsd   %xmm12, -32(%rbp)       // save SR

    // ---- Compute left physical flux ----
    movsd   0(%r14), %xmm1          // rhoL
    movsd   8(%r14), %xmm2          // uL
    movsd   16(%r14), %xmm3         // vL
    movsd   24(%r14), %xmm4         // wL
    movsd   32(%r14), %xmm5         // pL
    movsd   -8(%rbp), %xmm6         // EL

    // fluxL0 = rho*u
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, -40(%rbp)

    // fluxL1 = rho*u^2 + p
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -48(%rbp)

    // fluxL2 = rho*u*v
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, -56(%rbp)

    // fluxL3 = rho*u*w
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, -64(%rbp)

    // fluxL4 = (E+p)*u
    movsd   %xmm6, %xmm0
    addsd   %xmm5, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, -72(%rbp)

    // ---- Compute right physical flux ----
    movsd   0(%r13), %xmm1          // rhoR
    movsd   8(%r13), %xmm2          // uR
    movsd   16(%r13), %xmm3         // vR
    movsd   24(%r13), %xmm4         // wR
    movsd   32(%r13), %xmm5         // pR
    movsd   -16(%rbp), %xmm6        // ER

    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, -80(%rbp)

    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -88(%rbp)

    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, -96(%rbp)

    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, -104(%rbp)

    movsd   %xmm6, %xmm0
    addsd   %xmm5, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, -112(%rbp)

    // Reload SL, SR
    movsd   -24(%rbp), %xmm11       // SL
    movsd   -32(%rbp), %xmm12       // SR

    // Check hybrid
    cmpq    $0, %r8
    je      .Lnot_hybrid

    // Hybrid path
    testq   %r12, %r12
    jnz     .Ldo_hlle
    testq   %r15, %r15
    jnz     .Ldo_hlle

.Lnot_hybrid:
    // HLLC path
    xorpd   %xmm15, %xmm15
    ucomisd %xmm11, %xmm15
    jbe     .Luse_left_flux

    // Compute qs
    movsd   0(%r13), %xmm1          // rhoR
    movsd   8(%r13), %xmm2          // uR
    movsd   32(%r13), %xmm3         // pR
    movsd   0(%r14), %xmm4          // rhoL
    movsd   8(%r14), %xmm5          // uL
    movsd   32(%r14), %xmm6         // pL

    // term1 = rhoR * uR * (SR - uR)
    movsd   %xmm12, %xmm7
    subsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    mulsd   %xmm1, %xmm7

    // term2 = rhoL * uL * (SL - uL)
    movsd   %xmm11, %xmm8
    subsd   %xmm5, %xmm8
    mulsd   %xmm5, %xmm8
    mulsd   %xmm4, %xmm8

    // numerator = term1 - term2 + pL - pR
    subsd   %xmm8, %xmm7
    addsd   %xmm6, %xmm7
    subsd   %xmm3, %xmm7

    // denominator = rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd   %xmm12, %xmm8
    subsd   %xmm2, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm11, %xmm9
    subsd   %xmm5, %xmm9
    mulsd   %xmm4, %xmm9
    subsd   %xmm9, %xmm8

    divsd   %xmm8, %xmm7            // qs
    movsd   %xmm7, -120(%rbp)       // save qs

    // ps = rhoL * (SL-uL) * (qs-uL) + pL
    movsd   %xmm11, %xmm0
    subsd   %xmm5, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm7, %xmm1
    subsd   %xmm5, %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm6, %xmm0
    movsd   %xmm0, -128(%rbp)       // save ps

    // if qs >= 0 -> left star
    xorpd   %xmm15, %xmm15
    ucomisd %xmm7, %xmm15
    jbe     .Luse_left_star

    // qs < 0
    ucomisd %xmm12, %xmm15
    jbe     .Luse_right_star

    // SR < 0
    jmp     .Luse_right_flux

.Luse_left_star:
    // Left side, S = SL
    movsd   -24(%rbp), %xmm11       // SL
    movsd   -120(%rbp), %xmm7       // qs
    movsd   -128(%rbp), %xmm8       // ps

    movsd   8(%r14), %xmm0          // uL
    movsd   %xmm11, %xmm1
    subsd   %xmm0, %xmm1            // SL - uL
    movsd   %xmm11, %xmm2
    subsd   %xmm7, %xmm2            // SL - qs
    divsd   %xmm2, %xmm1            // r

    movsd   0(%r14), %xmm3          // rhoL
    movsd   16(%r14), %xmm4         // vL
    movsd   24(%r14), %xmm5         // wL
    movsd   -8(%rbp), %xmm6         // EL

    // star0 = rhoL*r
    movsd   %xmm3, %xmm9
    mulsd   %xmm1, %xmm9
    // star1 = rhoL*r*qs
    movsd   %xmm9, %xmm10
    mulsd   %xmm7, %xmm10
    // star2 = rhoL*vL*r
    movsd   %xmm3, %xmm11
    mulsd   %xmm4, %xmm11
    mulsd   %xmm1, %xmm11
    // star3 = rhoL*wL*r
    movsd   %xmm3, %xmm12
    mulsd   %xmm5, %xmm12
    mulsd   %xmm1, %xmm12
    // star4 = EL*r + (ps*qs - pL*uL)/(S - qs)
    movsd   %xmm6, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm8, %xmm14
    mulsd   %xmm7, %xmm14
    movsd   32(%r14), %xmm15        // pL
    movsd   8(%r14), %xmm0          // uL
    mulsd   %xmm15, %xmm0
    subsd   %xmm0, %xmm14
    divsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13          // star4

    // flux = left_flux + SL*(star - left_conserved)
    movsd   -24(%rbp), %xmm0        // SL

    // flux0
    movsd   -40(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    subsd   %xmm3, %xmm9
    mulsd   %xmm0, %xmm9
    addsd   %xmm9, %xmm2
    movsd   %xmm2, -40(%rbp)

    // flux1
    movsd   -48(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    movsd   %xmm3, %xmm8
    mulsd   8(%r14), %xmm8
    subsd   %xmm8, %xmm10
    mulsd   %xmm0, %xmm10
    addsd   %xmm10, %xmm2
    movsd   %xmm2, -48(%rbp)

    // flux2
    movsd   -56(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    movsd   %xmm3, %xmm8
    mulsd   16(%r14), %xmm8
    subsd   %xmm8, %xmm11
    mulsd   %xmm0, %xmm11
    addsd   %xmm11, %xmm2
    movsd   %xmm2, -56(%rbp)

    // flux3
    movsd   -64(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    movsd   %xmm3, %xmm8
    mulsd   24(%r14), %xmm8
    subsd   %xmm8, %xmm12
    mulsd   %xmm0, %xmm12
    addsd   %xmm12, %xmm2
    movsd   %xmm2, -64(%rbp)

    // flux4
    movsd   -72(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    subsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13
    addsd   %xmm13, %xmm2
    movsd   %xmm2, -72(%rbp)

    jmp     .Lstore_flux

.Luse_right_star:
    // Right side, S = SR
    movsd   -32(%rbp), %xmm11       // SR
    movsd   -120(%rbp), %xmm7       // qs
    movsd   -128(%rbp), %xmm8       // ps

    movsd   8(%r13), %xmm0          // uR
    movsd   %xmm11, %xmm1
    subsd   %xmm0, %xmm1            // SR - uR
    movsd   %xmm11, %xmm2
    subsd   %xmm7, %xmm2            // SR - qs
    divsd   %xmm2, %xmm1            // r

    movsd   0(%r13), %xmm3          // rhoR
    movsd   16(%r13), %xmm4         // vR
    movsd   24(%r13), %xmm5         // wR
    movsd   -16(%rbp), %xmm6        // ER

    movsd   %xmm3, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm7, %xmm10
    movsd   %xmm3, %xmm11
    mulsd   %xmm4, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm3, %xmm12
    mulsd   %xmm5, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm8, %xmm14
    mulsd   %xmm7, %xmm14
    movsd   32(%r13), %xmm15        // pR
    movsd   8(%r13), %xmm0          // uR
    mulsd   %xmm15, %xmm0
    subsd   %xmm0, %xmm14
    divsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13          // star4

    movsd   -32(%rbp), %xmm0        // SR

    // flux0
    movsd   -80(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    subsd   %xmm3, %xmm9
    mulsd   %xmm0, %xmm9
    addsd   %xmm9, %xmm2
    movsd   %xmm2, -80(%rbp)

    // flux1
    movsd   -88(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    movsd   %xmm3, %xmm8
    mulsd   8(%r13), %xmm8
    subsd   %xmm8, %xmm10
    mulsd   %xmm0, %xmm10
    addsd   %xmm10, %xmm2
    movsd   %xmm2, -88(%rbp)

    // flux2
    movsd   -96(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    movsd   %xmm3, %xmm8
    mulsd   16(%r13), %xmm8
    subsd   %xmm8, %xmm11
    mulsd   %xmm0, %xmm11
    addsd   %xmm11, %xmm2
    movsd   %xmm2, -96(%rbp)

    // flux3
    movsd   -104(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    movsd   %xmm3, %xmm8
    mulsd   24(%r13), %xmm8
    subsd   %xmm8, %xmm12
    mulsd   %xmm0, %xmm12
    addsd   %xmm12, %xmm2
    movsd   %xmm2, -104(%rbp)

    // flux4
    movsd   -112(%rbp), %xmm1
    movsd   %xmm1, %xmm2
    subsd   %xmm6, %xmm13
    mulsd   %xmm0, %xmm13
    addsd   %xmm13, %xmm2
    movsd   %xmm2, -112(%rbp)

    jmp     .Lstore_flux_right

.Luse_left_flux:
    jmp     .Lstore_flux

.Luse_right_flux:
    jmp     .Lstore_flux_right

.Ldo_hlle:
    // HLLE flux
    xorpd   %xmm15, %xmm15
    ucomisd %xmm15, %xmm11
    ja      .Luse_left_flux        // SL > 0 -> left flux

    ucomisd %xmm15, %xmm12
    jb      .Luse_right_flux       // SR < 0 -> right flux

    // Mixed case
    movsd   %xmm12, %xmm0
    mulsd   %xmm11, %xmm0          // SR*SL
    movsd   %xmm12, %xmm1
    subsd   %xmm11, %xmm1          // SR-SL

    // comp0
    movsd   -40(%rbp), %xmm2
    mulsd   %xmm12, %xmm2
    movsd   -80(%rbp), %xmm3
    mulsd   %xmm11, %xmm3
    subsd   %xmm3, %xmm2
    movsd   0(%r13), %xmm3
    movsd   0(%r14), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, -40(%rbp)

    // comp1
    movsd   -48(%rbp), %xmm2
    mulsd   %xmm12, %xmm2
    movsd   -88(%rbp), %xmm3
    mulsd   %xmm11, %xmm3
    subsd   %xmm3, %xmm2
    movsd   0(%r13), %xmm3
    mulsd   8(%r13), %xmm3
    movsd   0(%r14), %xmm4
    mulsd   8(%r14), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, -48(%rbp)

    // comp2
    movsd   -56(%rbp), %xmm2
    mulsd   %xmm12, %xmm2
    movsd   -96(%rbp), %xmm3
    mulsd   %xmm11, %xmm3
    subsd   %xmm3, %xmm2
    movsd   0(%r13), %xmm3
    mulsd   16(%r13), %xmm3
    movsd   0(%r14), %xmm4
    mulsd   16(%r14), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, -56(%rbp)

    // comp3
    movsd   -64(%rbp), %xmm2
    mulsd   %xmm12, %xmm2
    movsd   -104(%rbp), %xmm3
    mulsd   %xmm11, %xmm3
    subsd   %xmm3, %xmm2
    movsd   0(%r13), %xmm3
    mulsd   24(%r13), %xmm3
    movsd   0(%r14), %xmm4
    mulsd   24(%r14), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, -64(%rbp)

    // comp4
    movsd   -72(%rbp), %xmm2
    mulsd   %xmm12, %xmm2
    movsd   -112(%rbp), %xmm3
    mulsd   %xmm11, %xmm3
    subsd   %xmm3, %xmm2
    movsd   -16(%rbp), %xmm3        // ER
    movsd   -8(%rbp), %xmm4         // EL
    subsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, -72(%rbp)

    jmp     .Lstore_flux

.Lstore_flux:
    // Store flux from -40..-72
    movq    %r10, %r11
    imulq   $5, %r11, %r11
    leaq    (%r9,%r11,8), %r11
    movsd   -40(%rbp), %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   -48(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -56(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -64(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -72(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lnext_face

.Lstore_flux_right:
    // Store flux from -80..-112
    movq    %r10, %r11
    imulq   $5, %r11, %r11
    leaq    (%r9,%r11,8), %r11
    movsd   -80(%rbp), %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -96(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -104(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -112(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lnext_face

.Lzero_flux:
    movq    %r10, %r11
    imulq   $5, %r11, %r11
    leaq    (%r9,%r11,8), %r11
    movsd   %xmm14, 0(%r11)
    movsd   %xmm14, 8(%r11)
    movsd   %xmm14, 16(%r11)
    movsd   %xmm14, 24(%r11)
    movsd   %xmm14, 32(%r11)
    jmp     .Lnext_face

.Lnext_face:
    incq    %r10
    jmp     .Lface_loop

.Ldone:
    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_riemann, .-spark_riemann
