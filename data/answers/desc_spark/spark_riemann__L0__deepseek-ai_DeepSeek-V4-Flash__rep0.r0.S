    .text
    .globl spark_riemann
    .type spark_riemann, @function

// void spark_riemann(long n, const double *qm, const double *qp,
//                    const long *shock, long hybrid, double tiny, double *flux)
// rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $256, %rsp

    // Save arguments and set up loop
    movq    %rdi, -8(%rbp)          // n
    movq    %rsi, -16(%rbp)         // qm
    movq    %rdx, -24(%rbp)         // qp
    movq    %rcx, -32(%rbp)         // shock
    movq    %r8, -40(%rbp)          // hybrid
    vmovsd  %xmm0, -48(%rbp)        // tiny
    movq    %r9, -56(%rbp)          // flux

    // Loop f = 0 to n
    xorl    %r15d, %r15d            // f = 0
.Lloop_f:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r15
    jg      .Lend

    // Compute addresses
    movq    -24(%rbp), %rax         // qp
    movq    %r15, %rcx
    shlq    $3, %rcx
    shlq    $3, %rcx                // 7*8*f = 56*f
    addq    %rcx, %rax              // L = qp + 56*f
    movq    -16(%rbp), %rdx         // qm
    leaq    56(%rdx), %rdx
    movq    %r15, %rcx
    shlq    $3, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rdx              // R = qm + 56*(f+1)

    movq    -56(%rbp), %rcx
    movq    %r15, %rsi
    shlq    $3, %rsi
    shlq    $2, %rsi                // 5*8*f = 40*f
    addq    %rsi, %rcx              // F = flux + 40*f

    // Load L and R values
    // rL = L[DENS], uL = L[VELX], pL = L[PRES]
    vmovsd  0(%rax), %xmm0          // rL
    vmovsd  8(%rax), %xmm1          // uL
    vmovsd  32(%rax), %xmm2         // pL
    // rR, uR, pR
    vmovsd  0(%rdx), %xmm3          // rR
    vmovsd  8(%rdx), %xmm4          // uR
    vmovsd  32(%rdx), %xmm5         // pR

    // Check tiny condition
    vmovsd  -48(%rbp), %xmm6        // tiny
    vxorpd  %xmm7, %xmm7, %xmm7
    vucomisd %xmm6, %xmm0           // rL < tiny ?
    jb      .Ltiny_case
    vucomisd %xmm7, %xmm0           // rL > 0 ?
    jbe     .Ltiny_case             // if rL <= 0 (but not zero) actually rL>0 condition fails
    // Actually need (rL < tiny && rL > 0). We'll check both.
    // Better: if rL >= tiny, skip. If rL <= 0, skip too (since not >0)
    // So: if rL >= tiny or rL <= 0 → no tiny.
    vucomisd %xmm6, %xmm0
    jae     .Lskip_tiny_L
    vucomisd %xmm7, %xmm0
    jbe     .Lskip_tiny_L
    jmp     .Ltiny_case
.Lskip_tiny_L:
    // Same for rR
    vucomisd %xmm6, %xmm3
    jae     .Lskip_tiny_R
    vucomisd %xmm7, %xmm3
    jbe     .Lskip_tiny_R
    jmp     .Ltiny_case
.Lskip_tiny_R:
    // pL
    vucomisd %xmm6, %xmm2
    jae     .Lskip_tiny_pL
    vucomisd %xmm7, %xmm2
    jbe     .Lskip_tiny_pL
    jmp     .Ltiny_case
.Lskip_tiny_pL:
    // pR
    vucomisd %xmm6, %xmm5
    jae     .Lcontinue_calcs
    vucomisd %xmm7, %xmm5
    jbe     .Lcontinue_calcs
.Ltiny_case:
    // F[0..4] = 0
    vxorpd  %xmm8, %xmm8, %xmm8
    vmovupd %xmm8, 0(%rcx)
    vmovupd %xmm8, 16(%rcx)
    vmovsd  %xmm8, 32(%rcx)
    jmp     .Lnext_f

.Lcontinue_calcs:
    // Compute cL = sqrt(gammaL * pL / rL)
    vmovsd  40(%rax), %xmm6         // gammaL
    vmulsd  %xmm6, %xmm2, %xmm6     // gammaL * pL
    vdivsd  %xmm0, %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6     // cL
    // cR
    vmovsd  40(%rdx), %xmm7         // gammaR
    vmulsd  %xmm7, %xmm5, %xmm7
    vdivsd  %xmm3, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7     // cR

    // SL = min(uL-cL, uR-cR)
    vmovsd  %xmm1, %xmm8
    vsubsd  %xmm6, %xmm8, %xmm8
    vmovsd  %xmm4, %xmm9
    vsubsd  %xmm7, %xmm9, %xmm9
    vminpd  %xmm9, %xmm8, %xmm8     // SL
    // SR = max(uL+cL, uR+cR)
    vmovsd  %xmm1, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9
    vmovsd  %xmm4, %xmm10
    vaddsd  %xmm7, %xmm10, %xmm10
    vmaxpd  %xmm10, %xmm9, %xmm9    // SR

    // Compute u2L, u2R
    vmovsd  8(%rax), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10  // ux^2
    vmovsd  16(%rax), %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  24(%rax), %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10  // u2L

    vmovsd  8(%rdx), %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vmovsd  16(%rdx), %xmm12
    vmulsd  %xmm12, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  24(%rdx), %xmm12
    vmulsd  %xmm12, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11  // u2R

    // UL[0..4]
    vmovsd  %xmm0, 0(%rsp)           // rL
    vmovsd  %xmm0, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12    // rL*uL
    vmovsd  %xmm12, 8(%rsp)
    vmovsd  %xmm0, %xmm12
    vmulsd  16(%rax), %xmm12, %xmm12 // rL*vy
    vmovsd  %xmm12, 16(%rsp)
    vmovsd  %xmm0, %xmm12
    vmulsd  24(%rax), %xmm12, %xmm12 // rL*vz
    vmovsd  %xmm12, 24(%rsp)
    // UL[4] = 0.5*rL*u2L + RHOE
    vmovsd  %xmm10, %xmm12
    vmovsd  .Lhalf(%rip), %xmm13
    vmulsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  48(%rax), %xmm12, %xmm12
    vmovsd  %xmm12, 32(%rsp)

    // UR[0..4]
    vmovsd  %xmm3, 40(%rsp)
    vmovsd  %xmm3, %xmm12
    vmulsd  %xmm4, %xmm12, %xmm12
    vmovsd  %xmm12, 48(%rsp)
    vmovsd  %xmm3, %xmm12
    vmulsd  16(%rdx), %xmm12, %xmm12
    vmovsd  %xmm12, 56(%rsp)
    vmovsd  %xmm3, %xmm12
    vmulsd  24(%rdx), %xmm12, %xmm12
    vmovsd  %xmm12, 64(%rsp)
    vmovsd  %xmm11, %xmm12
    vmulsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12
    vaddsd  48(%rdx), %xmm12, %xmm12
    vmovsd  %xmm12, 72(%rsp)

    // FL[0..4]
    vmovsd  %xmm0, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12    // FL0 = rL*uL
    vmovsd  %xmm12, 80(%rsp)
    // FL1 = FL0*uL+pL
    vmovsd  %xmm12, %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vaddsd  %xmm2, %xmm13, %xmm13
    vmovsd  %xmm13, 88(%rsp)
    // FL2 = FL0*vy
    vmovsd  %xmm12, %xmm13
    vmulsd  16(%rax), %xmm13, %xmm13
    vmovsd  %xmm13, 96(%rsp)
    // FL3
    vmovsd  %xmm12, %xmm13
    vmulsd  24(%rax), %xmm13, %xmm13
    vmovsd  %xmm13, 104(%rsp)
    // FL4 = (UL4+pL)*uL
    vmovsd  32(%rsp), %xmm13
    vaddsd  %xmm2, %xmm13, %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vmovsd  %xmm13, 112(%rsp)

    // FR[0..4]
    vmovsd  %xmm3, %xmm12
    vmulsd  %xmm4, %xmm12, %xmm12    // FR0
    vmovsd  %xmm12, 120(%rsp)
    vmovsd  %xmm12, %xmm13
    vmulsd  %xmm4, %xmm13, %xmm13
    vaddsd  %xmm5, %xmm13, %xmm13
    vmovsd  %xmm13, 128(%rsp)
    vmovsd  %xmm12, %xmm13
    vmulsd  16(%rdx), %xmm13, %xmm13
    vmovsd  %xmm13, 136(%rsp)
    vmovsd  %xmm12, %xmm13
    vmulsd  24(%rdx), %xmm13, %xmm13
    vmovsd  %xmm13, 144(%rsp)
    vmovsd  72(%rsp), %xmm13
    vaddsd  %xmm5, %xmm13, %xmm13
    vmulsd  %xmm4, %xmm13, %xmm13
    vmovsd  %xmm13, 152(%rsp)

    // hybrid && (shock[f] || shock[f+1])
    movq    -40(%rbp), %rax
    testq   %rax, %rax
    je      .Lnot_hybrid
    movq    -32(%rbp), %rbx
    movq    %r15, %rax
    shlq    $3, %rax
    movq    0(%rbx,%rax), %rax
    testq   %rax, %rax
    jne     .Lhybrid_case
    leaq    8(%rbx), %rbx
    movq    %r15, %rax
    shlq    $3, %rax
    movq    0(%rbx,%rax), %rax
    testq   %rax, %rax
    je      .Lnot_hybrid
.Lhybrid_case:
    // SL > 0 => FL
    vxorpd  %xmm9, %xmm9, %xmm9
    vucomisd %xmm9, %xmm8
    jbe     .Lhybrid_SL_not_pos
    // copy FL
    vmovupd 80(%rsp), %xmm10
    vmovupd %xmm10, 0(%rcx)
    vmovupd 96(%rsp), %xmm10
    vmovupd %xmm10, 16(%rcx)
    vmovsd  112(%rsp), %xmm10
    vmovsd  %xmm10, 32(%rcx)
    jmp     .Lnext_f
.Lhybrid_SL_not_pos:
    // SR < 0 => FR
    vucomisd %xmm9, %xmm9
    jb      .Lhybrid_SR_neg
    vmovupd 120(%rsp), %xmm10
    vmovupd %xmm10, 0(%rcx)
    vmovupd 136(%rsp), %xmm10
    vmovupd %xmm10, 16(%rcx)
    vmovsd  152(%rsp), %xmm10
    vmovsd  %xmm10, 32(%rcx)
    jmp     .Lnext_f
.Lhybrid_SR_neg:
    // else HLL: F[v] = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    // Prepare SRL = SR*SL
    vmovsd  %xmm9, %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10    // SL*SR
    vdivsd  %xmm9, %xmm10, %xmm11    // 1/(SR-SL) later? Actually let's compute loop
    // We'll do scalar loop for each v (0..4)
    xorl    %r14d, %r14d
.Lhybrid_vloop:
    movslq  %r14d, %rax
    shlq    $3, %rax
    // FLv = [rsp+80+rax]
    movq    80(%rsp,%rax), %xmm12
    // FRv
    movq    120(%rsp,%rax), %xmm13
    // URv-ULv
    movq    40(%rsp,%rax), %xmm14
    movq    0(%rsp,%rax), %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    // numerator = SR*FL - SL*FR + SR*SL*(UR-UL)
    vmovsd  %xmm12, %xmm12
    vmulsd  %xmm9, %xmm12, %xmm12    // SR*FL
    vmovsd  %xmm13, %xmm13
    vmulsd  %xmm8, %xmm13, %xmm13    // SL*FR
    vsubsd  %xmm13, %xmm12, %xmm12
    // + SR*SL*(UR-UL)
    vmovsd  %xmm14, %xmm14
    vmulsd  %xmm10, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    // divide by (SR-SL)
    vmovsd  %xmm9, %xmm13
    vsubsd  %xmm8, %xmm13, %xmm13
    vdivsd  %xmm13, %xmm12, %xmm12
    vmovsd  %xmm12, 0(%rcx,%rax)
    incl    %r14d
    cmpl    $5, %r14d
    jl      .Lhybrid_vloop
    jmp     .Lnext_f

.Lnot_hybrid:
    // if SL >= 0 => FL
    vxorpd  %xmm9, %xmm9, %xmm9
    vucomisd %xmm9, %xmm8
    jb      .LSL_neg
    vmovupd 80(%rsp), %xmm10
    vmovupd %xmm10, 0(%rcx)
    vmovupd 96(%rsp), %xmm10
    vmovupd %xmm10, 16(%rcx)
    vmovsd  112(%rsp), %xmm10
    vmovsd  %xmm10, 32(%rcx)
    jmp     .Lnext_f
.LSL_neg:
    // Compute qs, nL,dL,nR,dR,ps, S, US, etc.
    // qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
    //      / (rR*(SR-uR) - rL*(SL-uL))
    vmovsd  %xmm4, %xmm10
    vsubsd  %xmm9, %xmm10, %xmm10    // SR-uR
    vmovsd  %xmm3, %xmm11
    vmovsd  %xmm3, %xmm12
    vmulsd  %xmm4, %xmm12, %xmm12    // rR*uR
    vmulsd  %xmm10, %xmm12, %xmm12   // rR*uR*(SR-uR)
    vmovsd  %xmm1, %xmm10
    vsubsd  %xmm8, %xmm10, %xmm10    // SL-uL (сам SL)
    vmovsd  %xmm0, %xmm11
    vmulsd  %xmm1, %xmm11, %xmm11    // rL*uL
    vmulsd  %xmm10, %xmm11, %xmm11   // rL*uL*(SL-uL)
    vsubsd  %xmm11, %xmm12, %xmm12   // numerator1
    vaddsd  %xmm2, %xmm12, %xmm12
    vsubsd  %xmm5, %xmm12, %xmm12    // +pL - pR

    // denominator
    vmovsd  %xmm3, %xmm13
    vmulsd  %xmm10, %xmm13, %xmm13   // rR*(SR-uR)? wait we must compute (SR-uR) and (SL-uL) properly
    // Actually denom = rR*(SR-uR) - rL*(SL-uL)
    vmovsd  %xmm3, %xmm14
    vmovsd  %xmm4, %xmm15
    vsubsd  %xmm9, %xmm15, %xmm15    // SR-uR
    vmulsd  %xmm15, %xmm14, %xmm14   // rR*(SR-uR)
    vmovsd  %xmm0, %xmm15
    vmovsd  %xmm1, %xmm13
    vsubsd  %xmm8, %xmm13, %xmm13    // SL-uL
    vmulsd  %xmm13, %xmm15, %xmm15   // rL*(SL-uL)
    vsubsd  %xmm15, %xmm14, %xmm14   // denom
    vdivsd  %xmm14, %xmm12, %xmm12   // qs

    // nL = SL - uL; dL = SL - qs; nR = SR - uR; dR = SR - qs
    vmovsd  %xmm8, %xmm10
    vsubsd  %xmm1, %xmm10, %xmm10    // nL
    vmovsd  %xmm8, %xmm11
    vsubsd  %xmm12, %xmm11, %xmm11   // dL
    vmovsd  %xmm9, %xmm13
    vsubsd  %xmm4, %xmm13, %xmm13    // nR
    vmovsd  %xmm9, %xmm14
    vsubsd  %xmm12, %xmm14, %xmm14   // dR

    // ps = rL*nL*(qs-uL) + pL
    vmovsd  %xmm12, %xmm15
    vsubsd  %xmm1, %xmm15, %xmm15    // qs-uL
    vmovsd  %xmm0, %xmm15
    vmulsd  %xmm10, %xmm15, %xmm15   // rL*nL
    vmulsd  %xmm15, %xmm15, %xmm15    // must use another reg
    vmovsd  %xmm15, %xmm15
    vmovsd  %xmm10, %xmm15
    vmovsd  %xmm0, %xmm15
    // Let’s simplify: ps = ((rL*nL)*(qs-uL)) + pL
    vmovsd  %xmm10, %xmm15
    vmulsd  %xmm0, %xmm15, %xmm15    // rL*nL
    vmovsd  %xmm12, %xmm14
    vsubsd  %xmm1, %xmm14, %xmm14
    vmulsd  %xmm15, %xmm14, %xmm14
    vaddsd  %xmm2, %xmm14, %xmm14    // ps
    vmovsd  %xmm14, 160(%rsp)

    // Decide based on qs >= 0
    vxorpd  %xmm9, %xmm9, %xmm9
    vucomisd %xmm9, %xmm12
    jb      .Lqs_neg

    // qs >=0: S=SL, U=UL, FF=FL
    vmovsd  %xmm8, 168(%rsp)         // S
    // US0 = UL0*nL/dL
    vmovsd  0(%rsp), %xmm13
    vmulsd  %xmm10, %xmm13, %xmm13
    vdivsd  %xmm11, %xmm13, %xmm13
    vmovsd  %xmm13, 176(%rsp)        // US0
    // US1 = US0*qs
    vmulsd  %xmm12, %xmm13, %xmm13
    vmovsd  %xmm13, 184(%rsp)
    // US2 = UL2*nL/dL
    vmovsd  16(%rsp), %xmm13
    vmulsd  %xmm10, %xmm13, %xmm13
    vdivsd  %xmm11, %xmm13, %xmm13
    vmovsd  %xmm13, 192(%rsp)
    // US3
    vmovsd  24(%rsp), %xmm13
    vmulsd  %xmm10, %xmm13, %xmm13
    vdivsd  %xmm11, %xmm13, %xmm13
    vmovsd  %xmm13, 200(%rsp)
    // US4 = UL4*nL/dL + (ps*qs - pL*uL)/dL
    vmovsd  32(%rsp), %xmm13
    vmulsd  %xmm10, %xmm13, %xmm13
    vdivsd  %xmm11, %xmm13, %xmm13
    vmovsd  160(%rsp), %xmm14
    vmulsd  %xmm12, %xmm14, %xmm14
    vmovsd  %xmm2, %xmm15
    vmulsd  %xmm1, %xmm15, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vdivsd  %xmm11, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmovsd  %xmm13, 208(%rsp)

    // FF = FL, U=UL: copy FL and UL for loop
    // Then loop v: F[v] = FF[v] + S*(US[v]-U[v])
    vmovapd 80(%rsp), %xmm10
    vmovupd %xmm10, -64(%rbp)        // save FF
    vmovupd 96(%rsp), %xmm10
    vmovupd %xmm10, -48(%rbp)
    vmovsd  112(%rsp), %xmm10
    vmovsd  %xmm10, -32(%rbp)
    vmovupd 0(%rsp), %xmm10
    vmovupd %xmm10, -80(%rbp)        // save U
    vmovupd 16(%rsp), %xmm10
    vmovupd %xmm10, -64(%rbp)
    vmovsd  32(%rsp), %xmm10
    vmovsd  %xmm10, -48(%rbp)
    jmp     .Lcompose

.Lqs_neg:
    // SR >= 0
    vxorpd  %xmm9, %xmm9, %xmm9
    vucomisd %xmm9, %xmm9
    jb      .LSR_neg2
    // Actually check SR >= 0
    vucomisd %xmm9, %xmm9
    jb      .LSR_neg2
    vmovsd  %xmm9, %xmm9
    vucomisd %xmm9, %xmm9
    jb      .LSR_neg2
    // if SR >= 0 → S=SR, U=UR, FF=FR
    vmovsd  %xmm9, 168(%rsp)         // S
    // US0 = UR0*nR/dR
    vmovsd  40(%rsp), %xmm13
    vmovsd  %xmm13, %xmm13
    vmulsd  %xmm13, %xmm13, %xmm13   // avoid
    // use nR variable in xmm13 (nR stored)
    vmovsd  %xmm13, %xmm13
    vmovsd  40(%rsp), %xmm15
    vmulsd  %xmm13, %xmm15, %xmm15
    vdivsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, 176(%rsp)
    vmulsd  %xmm12, %xmm15, %xmm15
    vmovsd  %xmm15, 184(%rsp)
    vmovsd  56(%rsp), %xmm15
    vmulsd  %xmm13, %xmm15, %xmm15
    vdivsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, 192(%rsp)
    vmovsd  64(%rsp), %xmm15
    vmulsd  %xmm13, %xmm15, %xmm15
    vdivsd  %xmm14, %xmm15, %xmm15
    vmovsd  %xmm15, 200(%rsp)
    vmovsd  72(%rsp), %xmm15
    vmulsd  %xmm13, %xmm15, %xmm15
    vdivsd  %xmm14, %xmm15, %xmm15
    vmovsd  160(%rsp), %xmm14
    vmulsd  %xmm12, %xmm14, %xmm14
    vmovsd  %xmm5, %xmm16
    vmulsd  %xmm4, %xmm16, %xmm16
    vsubsd  %xmm16, %xmm14, %xmm14
    vdivsd  %xmm14, %xmm14, %xmm14   // ?
    // Actually we want (ps*qs - pR*uR)/dR
    vmovsd  160(%rsp), %xmm16
    vmulsd  %xmm12, %xmm16, %xmm16
    vmovsd  %xmm5, %xmm17
    vmulsd  %xmm4, %xmm17, %xmm17
    vsubsd  %xmm17, %xmm16, %xmm16
    vdivsd  %xmm14, %xmm16, %xmm16
    vaddsd  %xmm16, %xmm15, %xmm15
    vmovsd  %xmm15, 208(%rsp)

    // FF=FR, U=UR
    vmovapd 120(%rsp), %xmm10
    vmovupd %xmm10, -64(%rbp)
    vmovupd 136(%rsp), %xmm10
    vmovupd %xmm10, -48(%rbp)
    vmovsd  152(%rsp), %xmm10
    vmovsd  %xmm10, -32(%rbp)
    vmovupd 40(%rsp), %xmm10
    vmovupd %xmm10, -80(%rbp)
    vmovupd 56(%rsp), %xmm10
    vmovupd %xmm10, -64(%rbp)
    vmovsd  72(%rsp), %xmm10
    vmovsd  %xmm10, -48(%rbp)
    jmp     .Lcompose

.LSR_neg2:
    // else FR
    vmovupd 120(%rsp), %xmm10
    vmovupd %xmm10, 0(%rcx)
    vmovupd 136(%rsp), %xmm10
    vmovupd %xmm10, 16(%rcx)
    vmovsd  152(%rsp), %xmm10
    vmovsd  %xmm10, 32(%rcx)
    jmp     .Lnext_f

.Lcompose:
    // for v=0..4: F[v] = FF[v] + S*(US[v]-U[v])
    xorl    %r14d, %r14d
.Lcompose_loop:
    movslq  %r14d, %rax
    shlq    $3, %rax
    // FF[v] is at -64(%rbp)+rax
    movq    -64(%rbp,%rax), %xmm0
    // US[v] at 176(%rsp)+rax
    movq    176(%rsp,%rax), %xmm1
    // U[v] at -80(%rbp)+rax
    movq    -80(%rbp,%rax), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  168(%rsp), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rcx,%rax)
    incl    %r14d
    cmpl    $5, %r14d
    jl      .Lcompose_loop
    jmp     .Lnext_f

.Lnext_f:
    incq    %r15
    jmp     .Lloop_f
.Lend:
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.Lhalf: .double 0.5
