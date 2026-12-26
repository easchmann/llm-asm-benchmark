    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* 
   void spark_riemann(long n, const double *qm, const double *qp,
                      const long *shock, long hybrid, double tiny,
                      double *flux)
   System V AMD64 calling convention:
     rdi = n, rsi = qm, rdx = qp, rcx = shock,
     r8 = hybrid, xmm0 = tiny, r9 = flux
*/

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $320, %rsp

    movq    %rdi, %r10          # n
    movq    %rsi, %r11          # qm
    movq    %rdx, %r12          # qp
    movq    %rcx, %r13          # shock
    movq    %r8, %r14           # hybrid
    movq    %r9, %r15           # flux
    movsd   %xmm0, -8(%rbp)     # tiny

    xorq    %r8, %r8            # face index f = 0

.Lface_loop:
    cmpq    %r10, %r8
    jg      .Ldone

    # Compute cell offset: 56 bytes per cell (7 doubles)
    movq    %r8, %rax
    imulq   $56, %rax

    # Left state: qp[7*f], right state: qm[7*f]
    leaq    (%r12,%rax), %rbx   # rbx = &qp[7*f]
    leaq    (%r11,%rax), %rcx   # rcx = &qm[7*f]

    # Load left state
    movsd   0(%rbx), %xmm1      # rhoL
    movsd   8(%rbx), %xmm2      # uL
    movsd   16(%rbx), %xmm3     # vL
    movsd   24(%rbx), %xmm4     # wL
    movsd   32(%rbx), %xmm5     # pL
    movsd   40(%rbx), %xmm6     # gammaL
    movsd   48(%rbx), %xmm7     # eintL

    # Load right state
    movsd   0(%rcx), %xmm8      # rhoR
    movsd   8(%rcx), %xmm9      # uR
    movsd   16(%rcx), %xmm10    # vR
    movsd   24(%rcx), %xmm11    # wR
    movsd   32(%rcx), %xmm12    # pR
    movsd   40(%rcx), %xmm13    # gammaR
    movsd   48(%rcx), %xmm14    # eintR

    # Check tiny: if any density or pressure <= 0 or < tiny -> zero flux
    movsd   -8(%rbp), %xmm15    # tiny
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    jbe     .Lzero_flux
    ucomisd %xmm0, %xmm5
    jbe     .Lzero_flux
    ucomisd %xmm0, %xmm8
    jbe     .Lzero_flux
    ucomisd %xmm0, %xmm12
    jbe     .Lzero_flux
    ucomisd %xmm15, %xmm1
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm5
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm8
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm12
    jb      .Lzero_flux

    # Compute sound speeds
    movsd   %xmm6, %xmm0
    mulsd   %xmm5, %xmm0        # gammaL * pL
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -16(%rbp)    # cL

    movsd   %xmm13, %xmm0
    mulsd   %xmm12, %xmm0
    divsd   %xmm8, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -24(%rbp)    # cR

    # SL = min(uL - cL, uR - cR)
    movsd   8(%rbx), %xmm0
    subsd   -16(%rbp), %xmm0
    movsd   8(%rcx), %xmm15
    subsd   -24(%rbp), %xmm15
    minsd   %xmm15, %xmm0
    movsd   %xmm0, -32(%rbp)    # SL

    # SR = max(uL + cL, uR + cR)
    movsd   8(%rbx), %xmm0
    addsd   -16(%rbp), %xmm0
    movsd   8(%rcx), %xmm15
    addsd   -24(%rbp), %xmm15
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, -40(%rbp)    # SR

    # Check hybrid mode
    cmpq    $0, %r14
    je      .Lnot_hybrid

    # Hybrid: check shock flags
    movq    %r8, %rax
    movq    (%r13,%rax,8), %rax   # shock[f]
    testq   %rax, %rax
    jne     .Ldo_hlle

    movq    %r8, %rax
    incq    %rax
    movq    (%r13,%rax,8), %rax   # shock[f+1]
    testq   %rax, %rax
    jne     .Ldo_hlle
    jmp     .Lnot_hybrid

.Ldo_hlle:
    movsd   -32(%rbp), %xmm0    # SL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lleft_flux
    movsd   -40(%rbp), %xmm0    # SR
    ucomisd %xmm1, %xmm0
    jb      .Lright_flux

    # Compute left and right conserved energies
    movsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0        # uL^2
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm0
    movsd   %xmm4, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm0
    movsd   .Lhalf(%rip), %xmm15
    mulsd   %xmm15, %xmm0
    mulsd   %xmm1, %xmm0        # * rhoL  (xmm1 currently 0, need rhoL)
    # We need to reload rhoL
    movsd   0(%rbx), %xmm15
    mulsd   %xmm15, %xmm0       # 0.5 * rhoL * (...)
    addsd   %xmm7, %xmm0
    movsd   %xmm0, -48(%rbp)    # EL

    movsd   %xmm9, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm0
    movsd   %xmm11, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm0
    movsd   .Lhalf(%rip), %xmm15
    mulsd   %xmm15, %xmm0
    mulsd   %xmm8, %xmm0
    addsd   %xmm14, %xmm0
    movsd   %xmm0, -56(%rbp)    # ER

    # Compute flux array pointer
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rdx   # rdx = &flux[5*f]

    # HLLE formula: (SR*FL - SL*FR + SL*SR*(UR-UL)) / (SR-SL)
    movsd   -40(%rbp), %xmm0    # SR
    movsd   -32(%rbp), %xmm1    # SL
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2        # SR - SL
    movsd   %xmm2, -64(%rbp)    # denom
    movsd   .Lone(%rip), %xmm3
    divsd   %xmm2, %xmm3        # 1/(SR-SL)
    movsd   %xmm3, -72(%rbp)    # inv_denom

    # Component 0: mass
    # FL0 = rhoL*uL
    movsd   0(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    # FR0 = rhoR*uR
    movsd   0(%rcx), %xmm4
    mulsd   8(%rcx), %xmm4
    # numerator = SR*FL0 - SL*FR0 + SL*SR*(rhoR - rhoL)
    movsd   -40(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   -32(%rbp), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   0(%rcx), %xmm6
    subsd   0(%rbx), %xmm6     # rhoR - rhoL
    movsd   -32(%rbp), %xmm7
    mulsd   -40(%rbp), %xmm7   # SL*SR
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    mulsd   -72(%rbp), %xmm5
    movsd   %xmm5, 0(%rdx)

    # Component 1: x-momentum
    # FL1 = rhoL*uL^2 + pL
    movsd   0(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    addsd   32(%rbx), %xmm3
    # FR1 = rhoR*uR^2 + pR
    movsd   0(%rcx), %xmm4
    mulsd   8(%rcx), %xmm4
    mulsd   8(%rcx), %xmm4
    addsd   32(%rcx), %xmm4
    # numerator = SR*FL1 - SL*FR1 + SL*SR*(rhoR*uR - rhoL*uL)
    movsd   -40(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   -32(%rbp), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   0(%rcx), %xmm6
    mulsd   8(%rcx), %xmm6     # rhoR*uR
    movsd   0(%rbx), %xmm7
    mulsd   8(%rbx), %xmm7     # rhoL*uL
    subsd   %xmm7, %xmm6
    movsd   -32(%rbp), %xmm7
    mulsd   -40(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    mulsd   -72(%rbp), %xmm5
    movsd   %xmm5, 8(%rdx)

    # Component 2: y-momentum
    # FL2 = rhoL*uL*vL
    movsd   0(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    mulsd   16(%rbx), %xmm3
    # FR2 = rhoR*uR*vR
    movsd   0(%rcx), %xmm4
    mulsd   8(%rcx), %xmm4
    mulsd   16(%rcx), %xmm4
    # numerator = SR*FL2 - SL*FR2 + SL*SR*(rhoR*vR - rhoL*vL)
    movsd   -40(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   -32(%rbp), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   0(%rcx), %xmm6
    mulsd   16(%rcx), %xmm6    # rhoR*vR
    movsd   0(%rbx), %xmm7
    mulsd   16(%rbx), %xmm7    # rhoL*vL
    subsd   %xmm7, %xmm6
    movsd   -32(%rbp), %xmm7
    mulsd   -40(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    mulsd   -72(%rbp), %xmm5
    movsd   %xmm5, 16(%rdx)

    # Component 3: z-momentum
    # FL3 = rhoL*uL*wL
    movsd   0(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    mulsd   24(%rbx), %xmm3
    # FR3 = rhoR*uR*wR
    movsd   0(%rcx), %xmm4
    mulsd   8(%rcx), %xmm4
    mulsd   24(%rcx), %xmm4
    # numerator = SR*FL3 - SL*FR3 + SL*SR*(rhoR*wR - rhoL*wL)
    movsd   -40(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   -32(%rbp), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   0(%rcx), %xmm6
    mulsd   24(%rcx), %xmm6    # rhoR*wR
    movsd   0(%rbx), %xmm7
    mulsd   24(%rbx), %xmm7    # rhoL*wL
    subsd   %xmm7, %xmm6
    movsd   -32(%rbp), %xmm7
    mulsd   -40(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    mulsd   -72(%rbp), %xmm5
    movsd   %xmm5, 24(%rdx)

    # Component 4: energy
    # FL4 = (EL + pL)*uL
    movsd   -48(%rbp), %xmm3
    addsd   32(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    # FR4 = (ER + pR)*uR
    movsd   -56(%rbp), %xmm4
    addsd   32(%rcx), %xmm4
    mulsd   8(%rcx), %xmm4
    # numerator = SR*FL4 - SL*FR4 + SL*SR*(ER - EL)
    movsd   -40(%rbp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   -32(%rbp), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   -56(%rbp), %xmm6
    subsd   -48(%rbp), %xmm6  # ER - EL
    movsd   -32(%rbp), %xmm7
    mulsd   -40(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    mulsd   -72(%rbp), %xmm5
    movsd   %xmm5, 32(%rdx)

    jmp     .Lnext_face

.Lleft_flux:
    # Write left physical flux
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rdx

    movsd   0(%rbx), %xmm0
    mulsd   8(%rbx), %xmm0
    movsd   %xmm0, 0(%rdx)

    movsd   0(%rbx), %xmm0
    mulsd   8(%rbx), %xmm0
    mulsd   8(%rbx), %xmm0
    addsd   32(%rbx), %xmm0
    movsd   %xmm0, 8(%rdx)

    movsd   0(%rbx), %xmm0
    mulsd   8(%rbx), %xmm0
    mulsd   16(%rbx), %xmm0
    movsd   %xmm0, 16(%rdx)

    movsd   0(%rbx), %xmm0
    mulsd   8(%rbx), %xmm0
    mulsd   24(%rbx), %xmm0
    movsd   %xmm0, 24(%rdx)

    # EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eintL
    movsd   8(%rbx), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rbx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rbx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   0(%rbx), %xmm0
    addsd   48(%rbx), %xmm0
    addsd   32(%rbx), %xmm0    # + pL
    mulsd   8(%rbx), %xmm0
    movsd   %xmm0, 32(%rdx)

    jmp     .Lnext_face

.Lright_flux:
    # Write right physical flux
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rdx

    movsd   0(%rcx), %xmm0
    mulsd   8(%rcx), %xmm0
    movsd   %xmm0, 0(%rdx)

    movsd   0(%rcx), %xmm0
    mulsd   8(%rcx), %xmm0
    mulsd   8(%rcx), %xmm0
    addsd   32(%rcx), %xmm0
    movsd   %xmm0, 8(%rdx)

    movsd   0(%rcx), %xmm0
    mulsd   8(%rcx), %xmm0
    mulsd   16(%rcx), %xmm0
    movsd   %xmm0, 16(%rdx)

    movsd   0(%rcx), %xmm0
    mulsd   8(%rcx), %xmm0
    mulsd   24(%rcx), %xmm0
    movsd   %xmm0, 24(%rdx)

    # ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + eintR
    movsd   8(%rcx), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rcx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rcx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   0(%rcx), %xmm0
    addsd   48(%rcx), %xmm0
    addsd   32(%rcx), %xmm0    # + pR
    mulsd   8(%rcx), %xmm0
    movsd   %xmm0, 32(%rdx)

    jmp     .Lnext_face

.Lzero_flux:
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rbx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%rbx)
    movsd   %xmm0, 8(%rbx)
    movsd   %xmm0, 16(%rbx)
    movsd   %xmm0, 24(%rbx)
    movsd   %xmm0, 32(%rbx)
    jmp     .Lnext_face

.Lnot_hybrid:
    # HLLC flux computation
    movsd   -32(%rbp), %xmm0    # SL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lleft_flux

    # Compute qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
    #             / (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd   -40(%rbp), %xmm0    # SR
    subsd   8(%rcx), %xmm0      # SR - uR
    movsd   0(%rcx), %xmm15
    mulsd   %xmm0, %xmm15       # rhoR*(SR-uR)
    movsd   %xmm15, -80(%rbp)

    movsd   -32(%rbp), %xmm0    # SL
    subsd   8(%rbx), %xmm0      # SL - uL
    movsd   0(%rbx), %xmm15
    mulsd   %xmm0, %xmm15       # rhoL*(SL-uL)
    movsd   %xmm15, -88(%rbp)

    # numerator
    movsd   0(%rcx), %xmm0
    mulsd   8(%rcx), %xmm0      # rhoR*uR
    mulsd   -80(%rbp), %xmm0
    movsd   0(%rbx), %xmm15
    mulsd   8(%rbx), %xmm15     # rhoL*uL
    mulsd   -88(%rbp), %xmm15
    subsd   %xmm15, %xmm0
    addsd   32(%rbx), %xmm0     # + pL
    subsd   32(%rcx), %xmm0     # - pR
    movsd   %xmm0, -96(%rbp)

    # denominator
    movsd   -80(%rbp), %xmm0
    subsd   -88(%rbp), %xmm0
    movsd   %xmm0, -104(%rbp)

    movsd   -96(%rbp), %xmm0
    divsd   -104(%rbp), %xmm0
    movsd   %xmm0, -112(%rbp)   # qs

    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd   -88(%rbp), %xmm0    # rhoL*(SL-uL)
    movsd   -112(%rbp), %xmm1
    subsd   8(%rbx), %xmm1      # qs - uL
    mulsd   %xmm0, %xmm1
    addsd   32(%rbx), %xmm1
    movsd   %xmm1, -120(%rbp)   # ps

    # Check qs >= 0
    movsd   -112(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lleft_star

    # Check SR >= 0
    movsd   -40(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lright_star

    jmp     .Lright_flux

.Lleft_star:
    # S = SL
    movsd   -32(%rbp), %xmm0    # SL
    movsd   -112(%rbp), %xmm1   # qs
    movsd   -120(%rbp), %xmm2   # ps

    # r = (S-uL)/(S-qs)
    movsd   %xmm0, %xmm3
    subsd   8(%rbx), %xmm3
    movsd   %xmm0, %xmm4
    subsd   %xmm1, %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, -128(%rbp)   # r

    # Star states
    movsd   0(%rbx), %xmm15
    mulsd   %xmm3, %xmm15       # rho* = rhoL*r
    movsd   %xmm15, -136(%rbp)

    movsd   %xmm15, %xmm5
    mulsd   %xmm1, %xmm5        # momx* = rho* * qs
    movsd   %xmm5, -144(%rbp)

    movsd   0(%rbx), %xmm5
    mulsd   16(%rbx), %xmm5     # rhoL*vL
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -152(%rbp)

    movsd   0(%rbx), %xmm5
    mulsd   24(%rbx), %xmm5     # rhoL*wL
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -160(%rbp)

    # E* = EL*r + (ps*qs - pL*uL)/(S-qs)
    # First compute EL
    movsd   8(%rbx), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   16(%rbx), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   24(%rbx), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    mulsd   0(%rbx), %xmm5
    addsd   48(%rbx), %xmm5
    movsd   %xmm5, -168(%rbp)   # EL

    movsd   %xmm5, %xmm6
    mulsd   %xmm3, %xmm6        # EL*r
    movsd   %xmm2, %xmm7
    mulsd   %xmm1, %xmm7        # ps*qs
    movsd   32(%rbx), %xmm8
    mulsd   8(%rbx), %xmm8      # pL*uL
    subsd   %xmm8, %xmm7
    movsd   %xmm0, %xmm8
    subsd   %xmm1, %xmm8        # S-qs
    divsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, -176(%rbp)   # E*

    # Compute flux = left_flux + S*(star - left_conserved)
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rdx

    # Left flux components
    movsd   0(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    movsd   %xmm3, 0(%rdx)

    movsd   0(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    addsd   32(%rbx), %xmm3
    movsd   %xmm3, 8(%rdx)

    movsd   0(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    mulsd   16(%rbx), %xmm3
    movsd   %xmm3, 16(%rdx)

    movsd   0(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    mulsd   24(%rbx), %xmm3
    movsd   %xmm3, 24(%rdx)

    movsd   -168(%rbp), %xmm3
    addsd   32(%rbx), %xmm3
    mulsd   8(%rbx), %xmm3
    movsd   %xmm3, 32(%rdx)

    # Add S*(star - conserved)
    movsd   %xmm0, %xmm3        # S

    # mass
    movsd   -136(%rbp), %xmm4
    subsd   0(%rbx), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   0(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 0(%rdx)

    # x-momentum
    movsd   -144(%rbp), %xmm4
    movsd   0(%rbx), %xmm5
    mulsd   8(%rbx), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   8(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 8(%rdx)

    # y-momentum
    movsd   -152(%rbp), %xmm4
    movsd   0(%rbx), %xmm5
    mulsd   16(%rbx), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   16(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 16(%rdx)

    # z-momentum
    movsd   -160(%rbp), %xmm4
    movsd   0(%rbx), %xmm5
    mulsd   24(%rbx), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   24(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 24(%rdx)

    # energy
    movsd   -176(%rbp), %xmm4
    subsd   -168(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   32(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 32(%rdx)

    jmp     .Lnext_face

.Lright_star:
    # S = SR
    movsd   -40(%rbp), %xmm0    # SR
    movsd   -112(%rbp), %xmm1   # qs
    movsd   -120(%rbp), %xmm2   # ps

    # r = (S-uR)/(S-qs)
    movsd   %xmm0, %xmm3
    subsd   8(%rcx), %xmm3
    movsd   %xmm0, %xmm4
    subsd   %xmm1, %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, -128(%rbp)   # r

    # Star states
    movsd   0(%rcx), %xmm15
    mulsd   %xmm3, %xmm15       # rho* = rhoR*r
    movsd   %xmm15, -136(%rbp)

    movsd   %xmm15, %xmm5
    mulsd   %xmm1, %xmm5        # momx*
    movsd   %xmm5, -144(%rbp)

    movsd   0(%rcx), %xmm5
    mulsd   16(%rcx), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -152(%rbp)

    movsd   0(%rcx), %xmm5
    mulsd   24(%rcx), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -160(%rbp)

    # ER
    movsd   8(%rcx), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   16(%rcx), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   24(%rcx), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    mulsd   0(%rcx), %xmm5
    addsd   48(%rcx), %xmm5
    movsd   %xmm5, -168(%rbp)   # ER

    # E* = ER*r + (ps*qs - pR*uR)/(S-qs)
    movsd   %xmm5, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   32(%rcx), %xmm8
    mulsd   8(%rcx), %xmm8
    subsd   %xmm8, %xmm7
    movsd   %xmm0, %xmm8
    subsd   %xmm1, %xmm8
    divsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, -176(%rbp)   # E*

    # Compute flux = right_flux + S*(star - right_conserved)
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rdx

    # Right flux components
    movsd   0(%rcx), %xmm3
    mulsd   8(%rcx), %xmm3
    movsd   %xmm3, 0(%rdx)

    movsd   0(%rcx), %xmm3
    mulsd   8(%rcx), %xmm3
    mulsd   8(%rcx), %xmm3
    addsd   32(%rcx), %xmm3
    movsd   %xmm3, 8(%rdx)

    movsd   0(%rcx), %xmm3
    mulsd   8(%rcx), %xmm3
    mulsd   16(%rcx), %xmm3
    movsd   %xmm3, 16(%rdx)

    movsd   0(%rcx), %xmm3
    mulsd   8(%rcx), %xmm3
    mulsd   24(%rcx), %xmm3
    movsd   %xmm3, 24(%rdx)

    movsd   -168(%rbp), %xmm3
    addsd   32(%rcx), %xmm3
    mulsd   8(%rcx), %xmm3
    movsd   %xmm3, 32(%rdx)

    # Add S*(star - conserved)
    movsd   %xmm0, %xmm3        # S

    # mass
    movsd   -136(%rbp), %xmm4
    subsd   0(%rcx), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   0(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 0(%rdx)

    # x-momentum
    movsd   -144(%rbp), %xmm4
    movsd   0(%rcx), %xmm5
    mulsd   8(%rcx), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   8(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 8(%rdx)

    # y-momentum
    movsd   -152(%rbp), %xmm4
    movsd   0(%rcx), %xmm5
    mulsd   16(%rcx), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   16(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 16(%rdx)

    # z-momentum
    movsd   -160(%rbp), %xmm4
    movsd   0(%rcx), %xmm5
    mulsd   24(%rcx), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   24(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 24(%rdx)

    # energy
    movsd   -176(%rbp), %xmm4
    subsd   -168(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   32(%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 32(%rdx)

    jmp     .Lnext_face

.Lnext_face:
    incq    %r8
    jmp     .Lface_loop

.Ldone:
    addq    $320, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5
.Lone:
    .double 1.0

    .text
    .size spark_riemann, .-spark_riemann
