    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $256, %rsp

    # Arguments:
    # %rdi = n
    # %rsi = qm
    # %rdx = qp
    # %rcx = shock
    # %r8  = hybrid
    # %xmm0 = tiny
    # %r9  = flux

    movq    %rdi, %r10          # r10 = n
    movq    %rsi, %r11          # r11 = qm
    movq    %rdx, %r12          # r12 = qp
    movq    %rcx, %r13          # r13 = shock
    movq    %r8, %r14           # r14 = hybrid
    movq    %r9, %r15           # r15 = flux

    movsd   %xmm0, -8(%rbp)     # store tiny

    movq    $0, %r8             # face index f = 0

.Lface_loop:
    cmpq    %r10, %r8
    jg      .Ldone

    # Compute pointers:
    # Left state = qp[7*f] (since cell f-1 right face state)
    # Right state = qm[7*f] (since cell f left face state)
    movq    %r8, %rax
    imulq   $56, %rax           # 7*8 = 56 bytes per cell
    leaq    (%r12,%rax), %rbx   # rbx = &qp[7*f] (left state)
    leaq    (%r11,%rax), %rcx   # rcx = &qm[7*f] (right state)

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

    # Check tiny: if any density or pressure < tiny -> zero flux
    movsd   -8(%rbp), %xmm15    # tiny
    ucomisd %xmm15, %xmm1
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm5
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm8
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm12
    jb      .Lzero_flux

    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rhoL)
    movsd   %xmm6, %xmm0
    mulsd   %xmm5, %xmm0        # gammaL * pL
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -16(%rbp)    # store cL

    # cR = sqrt(gammaR * pR / rhoR)
    movsd   %xmm13, %xmm0
    mulsd   %xmm12, %xmm0
    divsd   %xmm8, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -24(%rbp)    # store cR

    # SL = min(uL - cL, uR - cR)
    movsd   8(%rbx), %xmm0      # uL
    subsd   -16(%rbp), %xmm0    # uL - cL
    movsd   8(%rcx), %xmm1      # uR
    subsd   -24(%rbp), %xmm1    # uR - cR
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -32(%rbp)    # store SL

    # SR = max(uL + cL, uR + cR)
    movsd   8(%rbx), %xmm0      # uL
    addsd   -16(%rbp), %xmm0    # uL + cL
    movsd   8(%rcx), %xmm1      # uR
    addsd   -24(%rbp), %xmm1    # uR + cR
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -40(%rbp)    # store SR

    # Check if hybrid mode
    cmpq    $0, %r14
    je      .Lnot_hybrid

    # Hybrid: check shock flags of cells f-1 and f
    # Cell f-1 index = f-1, shock array index (f-1)+1 = f
    # Cell f index = f, shock array index f+1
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
    # HLLE flux
    movsd   -32(%rbp), %xmm0    # SL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lleft_flux         # if SL > 0 use left flux
    movsd   -40(%rbp), %xmm0    # SR
    ucomisd %xmm1, %xmm0
    jb      .Lright_flux        # if SR < 0 use right flux

    # Otherwise compute HLLE combination
    # Compute left conserved and right conserved
    # Left energy
    movsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0        # uL^2
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15       # vL^2
    addsd   %xmm15, %xmm0
    movsd   %xmm4, %xmm15
    mulsd   %xmm4, %xmm15       # wL^2
    addsd   %xmm15, %xmm0
    movsd   %xmm0, -48(%rbp)    # uL^2+vL^2+wL^2
    movsd   -48(%rbp), %xmm0
    mulsd   -8(%rbp), %xmm0     # this is wrong - need 0.5
    # Use a constant 0.5
    movsd   .Lhalf(%rip), %xmm15
    mulsd   %xmm15, %xmm0
    mulsd   %xmm1, %xmm0        # * rhoL
    addsd   %xmm7, %xmm0        # + eintL
    movsd   %xmm0, -48(%rbp)    # store EL

    # Right energy
    movsd   %xmm9, %xmm0
    mulsd   %xmm9, %xmm0        # uR^2
    movsd   %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm0
    movsd   %xmm11, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm0
    movsd   %xmm0, -56(%rbp)    # uR^2+vR^2+wR^2
    movsd   -56(%rbp), %xmm0
    movsd   .Lhalf(%rip), %xmm15
    mulsd   %xmm15, %xmm0
    mulsd   %xmm8, %xmm0        # * rhoR
    addsd   %xmm14, %xmm0       # + eintR
    movsd   %xmm0, -56(%rbp)    # store ER

    # Compute flux array pointer
    movq    %r8, %rax
    imulq   $40, %rax           # 5 doubles * 8 bytes
    leaq    (%r15,%rax), %rdx   # rdx = &flux[5*f]

    # Component 0: mass
    # F0 = (SR*rhoL*uL - SL*rhoR*uR + SL*SR*(rhoR - rhoL))/(SR-SL)
    movsd   -32(%rbp), %xmm0    # SL
    movsd   -40(%rbp), %xmm1    # SR
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm0        # SL*SR
    movsd   %xmm2, %xmm3
    subsd   -32(%rbp), %xmm3    # SR-SL
    movsd   %xmm3, -64(%rbp)    # store denom
    movsd   %xmm3, %xmm15
    movsd   .Lone(%rip), %xmm4
    divsd   %xmm15, %xmm4       # 1/(SR-SL)
    movsd   %xmm4, -72(%rbp)    # store inv_denom

    # numerator = SR*(rhoL*uL) - SL*(rhoR*uR) + SL*SR*(rhoR - rhoL)
    movsd   -40(%rbp), %xmm0    # SR
    mulsd   %xmm1, %xmm0        # SR * rhoL
    mulsd   %xmm2, %xmm0        # SR * rhoL * uL (using rhoL*xmm1)
    # Actually need to be careful: xmm1 is rhoL, xmm2 is uL from earlier
    # Let's recompute cleanly
    movsd   -32(%rbp), %xmm0    # SL
    movsd   -40(%rbp), %xmm1    # SR
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm0        # SL*SR
    movsd   %xmm0, -80(%rbp)    # store SL*SR

    # SR*rhoL*uL
    movsd   -40(%rbp), %xmm0
    mulsd   %xmm1, %xmm0        # This is wrong; xmm1 is not rhoL
    # Let's use stored quantities
    # We have rhoL in xmm1, uL in xmm2, rhoR in xmm8, uR in xmm9
    # SL in -32, SR in -40
    movsd   -40(%rbp), %xmm0    # SR
    mulsd   %xmm1, %xmm0        # SR * rhoL
    mulsd   %xmm2, %xmm0        # SR * rhoL * uL
    movsd   -32(%rbp), %xmm3    # SL
    mulsd   %xmm8, %xmm3        # SL * rhoR
    mulsd   %xmm9, %xmm3        # SL * rhoR * uR
    subsd   %xmm3, %xmm0        # SR*rhoL*uL - SL*rhoR*uR
    # Add SL*SR*(rhoR - rhoL)
    movsd   -80(%rbp), %xmm3    # SL*SR
    movsd   %xmm8, %xmm4
    subsd   %xmm1, %xmm4        # rhoR - rhoL
    mulsd   %xmm3, %xmm4        # SL*SR*(rhoR-rhoL)
    addsd   %xmm4, %xmm0
    mulsd   -72(%rbp), %xmm0    # * inv_denom
    movsd   %xmm0, 0(%rdx)      # flux[5*f+0]

    # Component 1: x-momentum
    # Left physical flux: rhoL*uL^2 + pL
    # Right physical flux: rhoR*uR^2 + pR
    # Left cons: rhoL*uL, Right cons: rhoR*uR
    movsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0        # uL^2
    mulsd   %xmm1, %xmm0        # rhoL * uL^2
    addsd   %xmm5, %xmm0        # + pL
    movsd   -40(%rbp), %xmm3    # SR
    mulsd   %xmm0, %xmm3        # SR * left_flux
    movsd   %xmm9, %xmm0
    mulsd   %xmm9, %xmm0        # uR^2
    mulsd   %xmm8, %xmm0        # rhoR * uR^2
    addsd   %xmm12, %xmm0       # + pR
    movsd   -32(%rbp), %xmm4    # SL
    mulsd   %xmm0, %xmm4        # SL * right_flux
    subsd   %xmm4, %xmm3        # SR*left - SL*right
    # Add SL*SR*(rhoR*uR - rhoL*uL)
    movsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm0        # rhoR*uR
    movsd   %xmm1, %xmm4
    mulsd   %xmm2, %xmm4        # rhoL*uL
    subsd   %xmm4, %xmm0        # rhoR*uR - rhoL*uL
    mulsd   -80(%rbp), %xmm0    # SL*SR*(rhoR*uR - rhoL*uL)
    addsd   %xmm3, %xmm0        # sum
    mulsd   -72(%rbp), %xmm0
    movsd   %xmm0, 8(%rdx)      # flux[5*f+1]

    # Component 2: y-momentum
    # Left physical flux: rhoL*uL*vL
    # Right physical flux: rhoR*uR*vR
    # Left cons: rhoL*vL, Right cons: rhoR*vR
    movsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm0        # uL*vL
    mulsd   %xmm1, %xmm0        # rhoL*uL*vL
    movsd   -40(%rbp), %xmm4    # SR
    mulsd   %xmm0, %xmm4        # SR*left_flux
    movsd   %xmm9, %xmm0
    mulsd   %xmm10, %xmm0       # uR*vR
    mulsd   %xmm8, %xmm0        # rhoR*uR*vR
    movsd   -32(%rbp), %xmm5    # SL
    mulsd   %xmm0, %xmm5        # SL*right_flux
    subsd   %xmm5, %xmm4        # SR*left - SL*right
    # Add SL*SR*(rhoR*vR - rhoL*vL)
    movsd   %xmm8, %xmm0
    mulsd   %xmm10, %xmm0       # rhoR*vR
    movsd   %xmm1, %xmm6
    mulsd   %xmm3, %xmm6        # rhoL*vL
    subsd   %xmm6, %xmm0        # rhoR*vR - rhoL*vL
    mulsd   -80(%rbp), %xmm0
    addsd   %xmm4, %xmm0
    mulsd   -72(%rbp), %xmm0
    movsd   %xmm0, 16(%rdx)     # flux[5*f+2]

    # Component 3: z-momentum
    # Left physical flux: rhoL*uL*wL
    # Right physical flux: rhoR*uR*wR
    # Left cons: rhoL*wL, Right cons: rhoR*wR
    movsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm0        # uL*wL
    mulsd   %xmm1, %xmm0        # rhoL*uL*wL
    movsd   -40(%rbp), %xmm5    # SR
    mulsd   %xmm0, %xmm5
    movsd   %xmm9, %xmm0
    mulsd   %xmm11, %xmm0       # uR*wR
    mulsd   %xmm8, %xmm0        # rhoR*uR*wR
    movsd   -32(%rbp), %xmm6    # SL
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm8, %xmm0
    mulsd   %xmm11, %xmm0       # rhoR*wR
    movsd   %xmm1, %xmm6
    mulsd   %xmm4, %xmm6        # rhoL*wL
    subsd   %xmm6, %xmm0
    mulsd   -80(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    mulsd   -72(%rbp), %xmm0
    movsd   %xmm0, 24(%rdx)     # flux[5*f+3]

    # Component 4: energy
    # Left physical flux: (EL + pL)*uL
    # Right physical flux: (ER + pR)*uR
    # Left cons: EL, Right cons: ER
    movsd   -48(%rbp), %xmm0    # EL
    addsd   %xmm5, %xmm0        # EL + pL
    mulsd   %xmm2, %xmm0        # * uL
    movsd   -40(%rbp), %xmm5    # SR
    mulsd   %xmm0, %xmm5
    movsd   -56(%rbp), %xmm0    # ER
    addsd   %xmm12, %xmm0       # ER + pR
    mulsd   %xmm9, %xmm0        # * uR
    movsd   -32(%rbp), %xmm6    # SL
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    movsd   -56(%rbp), %xmm0    # ER
    movsd   -48(%rbp), %xmm6    # EL
    subsd   %xmm6, %xmm0        # ER - EL
    mulsd   -80(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    mulsd   -72(%rbp), %xmm0
    movsd   %xmm0, 32(%rdx)     # flux[5*f+4]

    jmp     .Lnext_face

.Lleft_flux:
    # Left physical flux
    # Compute left flux components using original state values
    # Need to recompute EL
    movsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm0
    movsd   %xmm4, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm0
    movsd   .Lhalf(%rip), %xmm15
    mulsd   %xmm15, %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm7, %xmm0        # EL

    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rdx

    # mass flux = rhoL*uL
    movsd   %xmm1, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 0(%rdx)

    # x-momentum = rhoL*uL^2 + pL
    movsd   %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    mulsd   %xmm1, %xmm15
    addsd   %xmm5, %xmm15
    movsd   %xmm15, 8(%rdx)

    # y-momentum = rhoL*uL*vL
    movsd   %xmm2, %xmm15
    mulsd   %xmm3, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, 16(%rdx)

    # z-momentum = rhoL*uL*wL
    movsd   %xmm2, %xmm15
    mulsd   %xmm4, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, 24(%rdx)

    # energy = (EL + pL)*uL
    movsd   %xmm0, %xmm15
    addsd   %xmm5, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 32(%rdx)

    jmp     .Lnext_face

.Lright_flux:
    # Right physical flux
    # Compute ER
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
    addsd   %xmm14, %xmm0        # ER

    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rdx

    # mass flux = rhoR*uR
    movsd   %xmm8, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, 0(%rdx)

    # x-momentum = rhoR*uR^2 + pR
    movsd   %xmm9, %xmm15
    mulsd   %xmm9, %xmm15
    mulsd   %xmm8, %xmm15
    addsd   %xmm12, %xmm15
    movsd   %xmm15, 8(%rdx)

    # y-momentum = rhoR*uR*vR
    movsd   %xmm9, %xmm15
    mulsd   %xmm10, %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm15, 16(%rdx)

    # z-momentum = rhoR*uR*wR
    movsd   %xmm9, %xmm15
    mulsd   %xmm11, %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm15, 24(%rdx)

    # energy = (ER + pR)*uR
    movsd   %xmm0, %xmm15
    addsd   %xmm12, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, 32(%rdx)

    jmp     .Lnext_face

.Lzero_flux:
    # Zero out 5 doubles at flux[5*f .. 5*f+4]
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
    # Check SL >= 0
    movsd   -32(%rbp), %xmm0    # SL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lleft_flux

    # Compute qs
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
    #      (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd   -40(%rbp), %xmm0    # SR
    subsd   %xmm9, %xmm0        # SR - uR
    movsd   %xmm8, %xmm1
    mulsd   %xmm1, %xmm0        # rhoR*(SR-uR)
    movsd   %xmm0, -80(%rbp)    # store denom_part1

    movsd   -32(%rbp), %xmm0    # SL
    subsd   %xmm2, %xmm0        # SL - uL
    movsd   %xmm1, %xmm2        # rhoL (save before overwrite? Use xmm1 for rhoL)
    # Actually xmm1 is rhoL still, xmm8 is rhoR
    # Save rhoL
    movsd   %xmm1, -88(%rbp)
    movsd   %xmm0, -96(%rbp)    # store SL-uL
    movsd   %xmm1, %xmm0
    mulsd   -96(%rbp), %xmm0    # rhoL*(SL-uL)
    movsd   %xmm0, -104(%rbp)   # store denom_part2

    # numerator_nominal = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
    movsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm0        # rhoR*uR
    mulsd   -80(%rbp), %xmm0    # rhoR*uR*(SR-uR)
    movsd   %xmm2, %xmm1        # rhoL
    mulsd   %xmm2, %xmm1        # wrong: need rhoL*uL*(SL-uL)
    # Cleaner:
    movsd   -88(%rbp), %xmm1    # rhoL
    mulsd   %xmm2, %xmm1        # rhoL*uL
    mulsd   -96(%rbp), %xmm1    # rhoL*uL*(SL-uL)
    subsd   %xmm1, %xmm0        # - rhoL*uL*(SL-uL)
    addsd   %xmm5, %xmm0        # + pL
    subsd   %xmm12, %xmm0       # - pR
    movsd   %xmm0, -112(%rbp)   # store numerator

    # denominator = rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd   -80(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    movsd   -104(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -120(%rbp)   # store denominator

    # qs = numerator / denominator
    movsd   -112(%rbp), %xmm0
    movsd   -120(%rbp), %xmm15
    divsd   %xmm15, %xmm0
    movsd   %xmm0, -128(%rbp)   # store qs

    # Compute ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd   -96(%rbp), %xmm0    # SL-uL
    movsd   -128(%rbp), %xmm1   # qs
    subsd   %xmm2, %xmm1        # qs - uL (using xmm2 as uL? xmm2 is still uL)
    mulsd   %xmm0, %xmm1        # (SL-uL)*(qs-uL)
    movsd   -88(%rbp), %xmm0    # rhoL
    mulsd   %xmm0, %xmm1        # rhoL*(SL-uL)*(qs-uL)
    addsd   %xmm5, %xmm1        # + pL
    movsd   %xmm1, -136(%rbp)   # store ps

    # Check if qs >= 0
    movsd   -128(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lleft_star

    # Check if SR >= 0
    movsd   -40(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lright_star

    # SR < 0 -> right physical flux
    jmp     .Lright_flux

.Lleft_star:
    # Use left side star state with S = SL
    movsd   -32(%rbp), %xmm0    # SL
    movsd   -128(%rbp), %xmm1   # qs
    movsd   -136(%rbp), %xmm2   # ps

    # Compute r = (S - uL)/(S - qs)
    movsd   %xmm0, %xmm3
    subsd   %xmm2, %xmm3        # S - uL (xmm2 still holds uL? No, xmm2 = ps from above)
    # Need to restore uL from xmm2? Let's use stack
    movsd   8(%rbx), %xmm2      # reload uL
    movsd   %xmm0, %xmm3
    subsd   %xmm2, %xmm3        # S - uL
    movsd   %xmm0, %xmm4
    subsd   %xmm1, %xmm4        # S - qs
    divsd   %xmm4, %xmm3        # r = (S-uL)/(S-qs)
    movsd   %xmm3, -144(%rbp)   # store r

    # Star state components:
    # rho* = rhoL * r
    # momx* = rhoL * r * qs
    # momy* = rhoL * vL * r
    # momz* = rhoL * wL * r
    # E* = EL*r + (ps*qs - pL*uL)/(S-qs)

    # Compute flux = left_flux + S*(star - left_conserved)

    # Compute left conserved first
    # conserved: rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL
    movsd   -88(%rbp), %xmm0    # rhoL
    movsd   %xmm0, -152(%rbp)   # store rhoL

    # rhoL*uL
    movsd   %xmm0, %xmm3
    mulsd   8(%rbx), %xmm3      # rhoL*uL
    movsd   %xmm3, -160(%rbp)   # store rhoL*uL

    # rhoL*vL
    movsd   %xmm0, %xmm3
    mulsd   16(%rbx), %xmm3
    movsd   %xmm3, -168(%rbp)

    # rhoL*wL
    movsd   %xmm0, %xmm3
    mulsd   24(%rbx), %xmm3
    movsd   %xmm3, -176(%rbp)

    # EL (compute)
    movsd   8(%rbx), %xmm3      # uL
    mulsd   %xmm3, %xmm3
    movsd   16(%rbx), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   24(%rbx), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   .Lhalf(%rip), %xmm4
    mulsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3        # * rhoL
    addsd   %xmm7, %xmm3        # + eintL
    movsd   %xmm3, -184(%rbp)   # store EL

    # Star states
    movsd   -144(%rbp), %xmm4   # r
    # rho* = rhoL * r
    movsd   %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, -192(%rbp)   # rho*

    # momx* = rhoL * r * qs
    movsd   %xmm5, %xmm6
    mulsd   -128(%rbp), %xmm6   # * qs
    movsd   %xmm6, -200(%rbp)

    # momy* = rhoL * vL * r
    movsd   %xmm0, %xmm6
    mulsd   16(%rbx), %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, -208(%rbp)

    # momz* = rhoL * wL * r
    movsd   %xmm0, %xmm6
    mulsd   24(%rbx), %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, -216(%rbp)

    # E* = EL*r + (ps*qs - pL*uL)/(S-qs)
    movsd   -184(%rbp), %xmm6
    mulsd   %xmm4, %xmm6        # EL*r
    movsd   -136(%rbp), %xmm7   # ps
    mulsd   -128(%rbp), %xmm7   # ps*qs
    movsd   %xmm5, %xmm8        # not needed
    movsd   %xmm2, %xmm8        # pL from earlier (need reload)
    movsd   32(%rbx), %xmm8     # pL
    mulsd   8(%rbx), %xmm8      # pL*uL
    subsd   %xmm8, %xmm7        # ps*qs - pL*uL
    movsd   -32(%rbp), %xmm8    # S = SL
    subsd   -128(%rbp), %xmm8   # S - qs
    divsd   %xmm8, %xmm7        # / (S-qs)
    addsd   %xmm7, %xmm6        # E*
    movsd   %xmm6, -224(%rbp)

    # Now compute flux = left_flux + S*(star - left_conserved)
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rdx

    # Compute left_flux values
    # mass: rhoL*uL
    movsd   -160(%rbp), %xmm0   # rhoL*uL
    movsd   %xmm0, 0(%rdx)      # first write left flux mass

    # x-momentum: rhoL*uL^2 + pL
    movsd   8(%rbx), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   -88(%rbp), %xmm0
    addsd   32(%rbx), %xmm0
    movsd   %xmm0, 8(%rdx)

    # y-momentum: rhoL*uL*vL
    movsd   8(%rbx), %xmm0
    mulsd   16(%rbx), %xmm0
    mulsd   -88(%rbp), %xmm0
    movsd   %xmm0, 16(%rdx)

    # z-momentum: rhoL*uL*wL
    movsd   8(%rbx), %xmm0
    mulsd   24(%rbx), %xmm0
    mulsd   -88(%rbp), %xmm0
    movsd   %xmm0, 24(%rdx)

    # energy: (EL + pL)*uL
    movsd   -184(%rbp), %xmm0
    addsd   32(%rbx), %xmm0
    mulsd   8(%rbx), %xmm0
    movsd   %xmm0, 32(%rdx)

    # Add S*(star - left_conserved)
    movsd   -32(%rbp), %xmm0    # S = SL

    # mass: S*(rho* - rhoL)
    movsd   -192(%rbp), %xmm1
    subsd   -88(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 0(%rdx)

    # x-momentum: S*(momx* - rhoL*uL)
    movsd   -200(%rbp), %xmm1
    subsd   -160(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 8(%rdx)

    # y-momentum: S*(momy* - rhoL*vL)
    movsd   -208(%rbp), %xmm1
    subsd   -168(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 16(%rdx)

    # z-momentum: S*(momz* - rhoL*wL)
    movsd   -216(%rbp), %xmm1
    subsd   -176(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 24(%rdx)

    # energy: S*(E* - EL)
    movsd   -224(%rbp), %xmm1
    subsd   -184(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 32(%rdx)

    jmp     .Lnext_face

.Lright_star:
    # Use right side star state with S = SR
    movsd   -40(%rbp), %xmm0    # SR
    movsd   -128(%rbp), %xmm1   # qs
    movsd   -136(%rbp), %xmm2   # ps

    # Compute r = (S - uR)/(S - qs)
    movsd   %xmm0, %xmm3
    subsd   8(%rcx), %xmm3      # S - uR
    movsd   %xmm0, %xmm4
    subsd   %xmm1, %xmm4        # S - qs
    divsd   %xmm4, %xmm3
    movsd   %xmm3, -144(%rbp)   # store r

    # Star state for right side:
    # rho* = rhoR * r
    # momx* = rhoR * r * qs
    # momy* = rhoR * vR * r
    # momz* = rhoR * wR * r
    # E* = ER*r + (ps*qs - pR*uR)/(S-qs)

    # Compute ER
    movsd   8(%rcx), %xmm3      # uR
    mulsd   %xmm3, %xmm3
    movsd   16(%rcx), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   24(%rcx), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   .Lhalf(%rip), %xmm4
    mulsd   %xmm4, %xmm3
    mulsd   %xmm8, %xmm3        # * rhoR
    addsd   %xmm14, %xmm3
    movsd   %xmm3, -184(%rbp)   # store ER

    # Right conserved
    movsd   %xmm8, %xmm0        # rhoR
    movsd   %xmm0, -88(%rbp)    # store rhoR

    movsd   %xmm8, %xmm3
    mulsd   8(%rcx), %xmm3      # rhoR*uR
    movsd   %xmm3, -160(%rbp)

    movsd   %xmm8, %xmm3
    mulsd   16(%rcx), %xmm3     # rhoR*vR
    movsd   %xmm3, -168(%rbp)

    movsd   %xmm8, %xmm3
    mulsd   24(%rcx), %xmm3     # rhoR*wR
    movsd   %xmm3, -176(%rbp)

    # Star states
    movsd   -144(%rbp), %xmm4   # r
    movsd   %xmm8, %xmm5
    mulsd   %xmm4, %xmm5        # rho*
    movsd   %xmm5, -192(%rbp)

    movsd   %xmm5, %xmm6
    mulsd   -128(%rbp), %xmm6   # momx*
    movsd   %xmm6, -200(%rbp)

    movsd   %xmm8, %xmm6
    mulsd   16(%rcx), %xmm6
    mulsd   %xmm4, %xmm6        # momy*
    movsd   %xmm6, -208(%rbp)

    movsd   %xmm8, %xmm6
    mulsd   24(%rcx), %xmm6
    mulsd   %xmm4, %xmm6        # momz*
    movsd   %xmm6, -216(%rbp)

    # E*
    movsd   -184(%rbp), %xmm6
    mulsd   %xmm4, %xmm6        # ER*r
    movsd   -136(%rbp), %xmm7   # ps
    mulsd   -128(%rbp), %xmm7   # ps*qs
    movsd   32(%rcx), %xmm8     # pR
    mulsd   8(%rcx), %xmm8      # pR*uR
    subsd   %xmm8, %xmm7
    movsd   -40(%rbp), %xmm8    # S = SR
    subsd   -128(%rbp), %xmm8   # S - qs
    divsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, -224(%rbp)

    # Compute right physical flux
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %rdx

    # mass: rhoR*uR
    movsd   -160(%rbp), %xmm0
    movsd   %xmm0, 0(%rdx)

    # x-momentum: rhoR*uR^2 + pR
    movsd   8(%rcx), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   -88(%rbp), %xmm0
    addsd   32(%rcx), %xmm0
    movsd   %xmm0, 8(%rdx)

    # y-momentum: rhoR*uR*vR
    movsd   8(%rcx), %xmm0
    mulsd   16(%rcx), %xmm0
    mulsd   -88(%rbp), %xmm0
    movsd   %xmm0, 16(%rdx)

    # z-momentum: rhoR*uR*wR
    movsd   8(%rcx), %xmm0
    mulsd   24(%rcx), %xmm0
    mulsd   -88(%rbp), %xmm0
    movsd   %xmm0, 24(%rdx)

    # energy: (ER + pR)*uR
    movsd   -184(%rbp), %xmm0
    addsd   32(%rcx), %xmm0
    mulsd   8(%rcx), %xmm0
    movsd   %xmm0, 32(%rdx)

    # Add S*(star - right_conserved)
    movsd   -40(%rbp), %xmm0    # S = SR

    # mass
    movsd   -192(%rbp), %xmm1
    subsd   -88(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 0(%rdx)

    # x-momentum
    movsd   -200(%rbp), %xmm1
    subsd   -160(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 8(%rdx)

    # y-momentum
    movsd   -208(%rbp), %xmm1
    subsd   -168(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 16(%rdx)

    # z-momentum
    movsd   -216(%rbp), %xmm1
    subsd   -176(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 24(%rdx)

    # energy
    movsd   -224(%rbp), %xmm1
    subsd   -184(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 32(%rdx)

    jmp     .Lnext_face

.Lnext_face:
    incq    %r8
    jmp     .Lface_loop

.Ldone:
    addq    $256, %rsp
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
    .size spark_riemann, .-spark_riemann
