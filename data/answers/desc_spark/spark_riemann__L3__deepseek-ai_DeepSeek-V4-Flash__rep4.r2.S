    .text
    .globl spark_riemann

# spark_riemann(long n, const double *qm, const double *qp,
#               const long *shock, long hybrid, double tiny, double *flux)
# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp              # local storage

    # Store arguments
    movq    %rdi, %r12             # n
    movq    %rsi, %r13             # qm
    movq    %rdx, %r14             # qp
    movq    %rcx, %r15             # shock
    movq    %r9, %rbx              # flux
    movq    %r8, %rbp              # hybrid
    vmovsd  %xmm0, 56(%rsp)        # tiny

    xorl    %r10d, %r10d           # f = 0

.Lface_loop:
    cmpq    %r12, %r10
    jg      .Lend

    # Compute indices
    movq    %r10, %rax
    imulq   $7, %rax, %rax         # f*7
    movq    %rax, %r11             # left offset
    leaq    7(%rax), %r9           # right offset

    # Load left state from qp[f*7]
    vmovsd  (%r14,%r11,8), %xmm0   # rhoL
    vmovsd  8(%r14,%r11,8), %xmm1  # uL
    vmovsd  16(%r14,%r11,8), %xmm2 # vL
    vmovsd  24(%r14,%r11,8), %xmm3 # wL
    vmovsd  32(%r14,%r11,8), %xmm4 # pL
    vmovsd  40(%r14,%r11,8), %xmm5 # gammaL
    vmovsd  48(%r14,%r11,8), %xmm6 # eiL

    # Load right state from qm[(f+1)*7]
    vmovsd  (%r13,%r9,8), %xmm7    # rhoR
    vmovsd  8(%r13,%r9,8), %xmm8   # uR
    vmovsd  16(%r13,%r9,8), %xmm9  # vR
    vmovsd  24(%r13,%r9,8), %xmm10 # wR
    vmovsd  32(%r13,%r9,8), %xmm11 # pR
    vmovsd  40(%r13,%r9,8), %xmm12 # gammaR
    vmovsd  48(%r13,%r9,8), %xmm13 # eiR

    # Check for tiny values (densities and pressures)
    vmovsd  56(%rsp), %xmm14       # tiny
    vcomisd %xmm14, %xmm0
    jbe     .Lzero_flux
    vcomisd %xmm14, %xmm7
    jbe     .Lzero_flux
    vcomisd %xmm14, %xmm4
    jbe     .Lzero_flux
    vcomisd %xmm14, %xmm11
    jbe     .Lzero_flux

    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rhoL)
    vmulsd  %xmm5, %xmm4, %xmm14
    vdivsd  %xmm0, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14, %xmm14
    vmovsd  %xmm14, 0(%rsp)        # store cL

    # cR = sqrt(gammaR * pR / rhoR)
    vmulsd  %xmm12, %xmm11, %xmm14
    vdivsd  %xmm7, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14, %xmm14
    vmovsd  %xmm14, 8(%rsp)        # store cR

    # SL = min(uL - cL, uR - cR)
    vmovsd  0(%rsp), %xmm14        # cL
    vmovsd  %xmm1, %xmm5
    vsubsd  %xmm14, %xmm5, %xmm5   # uL - cL
    vmovsd  8(%rsp), %xmm14        # cR
    vmovsd  %xmm8, %xmm6
    vsubsd  %xmm14, %xmm6, %xmm6   # uR - cR
    vcomisd %xmm6, %xmm5
    jle     .LSL_ok
    vmovsd  %xmm6, %xmm5
.LSL_ok:
    vmovsd  %xmm5, 16(%rsp)        # store SL

    # SR = max(uL + cL, uR + cR)
    vmovsd  0(%rsp), %xmm14        # cL
    vmovsd  %xmm1, %xmm6
    vaddsd  %xmm14, %xmm6, %xmm6   # uL + cL
    vmovsd  8(%rsp), %xmm14        # cR
    vmovsd  %xmm8, %xmm5
    vaddsd  %xmm14, %xmm5, %xmm5   # uR + cR
    vcomisd %xmm5, %xmm6
    jge     .LSR_ok
    vmovsd  %xmm5, %xmm6
.LSR_ok:
    vmovsd  %xmm6, 24(%rsp)        # store SR

    # Check hybrid and shock flags
    testq   %rbp, %rbp
    jz      .Luse_HLLC

    movq    %r10, %rax
    decq    %rax
    movq    (%r15,%rax,8), %rax
    testq   %rax, %rax
    jne     .Luse_HLLE

    movq    %r10, %rax
    movq    (%r15,%rax,8), %rax
    testq   %rax, %rax
    jne     .Luse_HLLE

.Luse_HLLC:
    vmovsd  16(%rsp), %xmm14       # SL
    vxorpd  %xmm13, %xmm13, %xmm13
    vcomisd %xmm13, %xmm14
    jbe     .LSL_neg_check

    # SL >= 0, use left physical flux
    jmp     .Lwrite_left_flux

.LSL_neg_check:
    vmovsd  24(%rsp), %xmm14       # SR
    vmovsd  16(%rsp), %xmm13       # SL

    # Compute contact wave speed qs
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
    #       (rhoR*(SR-uR) - rhoL*(SL-uL))
    vmovsd  %xmm8, %xmm9
    vsubsd  %xmm8, %xmm14, %xmm9   # SR - uR
    vmulsd  %xmm7, %xmm9, %xmm9    # rhoR*(SR-uR)
    vmulsd  %xmm8, %xmm9, %xmm9    # rhoR*uR*(SR-uR)

    vmovsd  %xmm1, %xmm10
    vsubsd  %xmm1, %xmm13, %xmm10  # SL - uL
    vmulsd  %xmm0, %xmm10, %xmm10  # rhoL*(SL-uL)
    vmulsd  %xmm1, %xmm10, %xmm10  # rhoL*uL*(SL-uL)

    vsubsd  %xmm10, %xmm9, %xmm9   # numerator first part

    vmovsd  32(%r14,%r11,8), %xmm10 # pL
    vmovsd  32(%r13,%r9,8), %xmm11  # pR
    vsubsd  %xmm11, %xmm10, %xmm10  # pL - pR
    vaddsd  %xmm10, %xmm9, %xmm9    # full numerator

    # denominator
    vmovsd  %xmm8, %xmm10
    vsubsd  %xmm8, %xmm14, %xmm10   # SR - uR
    vmulsd  %xmm7, %xmm10, %xmm10   # rhoR*(SR-uR)

    vmovsd  %xmm1, %xmm11
    vsubsd  %xmm1, %xmm13, %xmm11   # SL - uL
    vmulsd  %xmm0, %xmm11, %xmm11   # rhoL*(SL-uL)

    vsubsd  %xmm11, %xmm10, %xmm10  # denominator

    vdivsd  %xmm10, %xmm9, %xmm9    # qs
    vmovsd  %xmm9, 32(%rsp)         # store qs

    # Compute contact pressure ps = rhoL*(SL-uL)*(qs-uL) + pL
    vmovsd  %xmm1, %xmm10
    vsubsd  %xmm1, %xmm13, %xmm10   # SL-uL
    vmulsd  %xmm0, %xmm10, %xmm10   # rhoL*(SL-uL)
    vmovsd  %xmm9, %xmm11
    vsubsd  %xmm1, %xmm11, %xmm11   # qs-uL
    vmulsd  %xmm10, %xmm11, %xmm11
    vmovsd  32(%r14,%r11,8), %xmm10 # pL
    vaddsd  %xmm10, %xmm11, %xmm11  # ps
    vmovsd  %xmm11, 40(%rsp)        # store ps

    # Check qs and SR
    vxorpd  %xmm10, %xmm10, %xmm10
    vcomisd %xmm10, %xmm9
    jb      .Lqs_neg

    # qs >= 0: left star state
    vmovsd  16(%rsp), %xmm14       # S = SL
    jmp     .Lcompute_star_L

.Lqs_neg:
    vmovsd  24(%rsp), %xmm14       # SR
    vxorpd  %xmm10, %xmm10, %xmm10
    vcomisd %xmm14, %xmm10
    jae     .LSR_neg_final

    # SR >= 0: right star state
    jmp     .Lcompute_star_R

.LSR_neg_final:
    # SR < 0: right physical flux
    jmp     .Lwrite_right_flux

.Lcompute_star_L:
    # Using left state
    vmovsd  16(%rsp), %xmm13       # SL
    vmovsd  32(%rsp), %xmm12       # qs
    vmovsd  40(%rsp), %xmm11       # ps

    # r = (S - uL) / (S - qs)
    vmovsd  %xmm13, %xmm10
    vsubsd  %xmm1, %xmm10, %xmm10  # S - uL
    vmovsd  %xmm13, %xmm9
    vsubsd  %xmm12, %xmm9, %xmm9   # S - qs
    vdivsd  %xmm9, %xmm10, %xmm10  # r

    # Star density = rhoL * r
    vmulsd  %xmm0, %xmm10, %xmm0   # rhoStar

    # Compute E_L
    vmulsd  %xmm1, %xmm1, %xmm9    # uL^2
    vmulsd  %xmm2, %xmm2, %xmm14   # vL^2
    vaddsd  %xmm14, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm14   # wL^2
    vaddsd  %xmm14, %xmm9, %xmm9
    vmovsd  (%r14,%r11,8), %xmm14  # original rhoL
    vmulsd  %xmm14, %xmm9, %xmm9   # rhoL * sum
    movsd   .Lhalf(%rip), %xmm14
    vmulsd  %xmm14, %xmm9, %xmm9   # 0.5*...
    vaddsd  %xmm6, %xmm9, %xmm9    # + eiL -> E_L

    # Star momentum components
    vmulsd  %xmm12, %xmm0, %xmm1   # rhoStar * qs
    vmulsd  %xmm0, %xmm2, %xmm2    # rhoStar * vL
    vmulsd  %xmm0, %xmm3, %xmm3    # rhoStar * wL

    # Star energy = E_L * r + (ps*qs - pL*uL)/(S-qs)
    vmulsd  %xmm10, %xmm9, %xmm4   # E_L * r
    vmulsd  %xmm12, %xmm11, %xmm5  # ps*qs
    vmovsd  32(%r14,%r11,8), %xmm14 # pL
    vmulsd  %xmm1, %xmm14, %xmm14  # pL*uL
    vsubsd  %xmm14, %xmm5, %xmm5   # ps*qs - pL*uL
    vmovsd  %xmm13, %xmm14
    vsubsd  %xmm12, %xmm14, %xmm14 # S - qs
    vdivsd  %xmm14, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4    # E_star

    # Save star state to stack
    vmovsd  %xmm0, 0(%rsp)         # rhoStar
    vmovsd  %xmm1, 8(%rsp)         # rhoStar*qs (momentum)
    vmovsd  %xmm2, 16(%rsp)        # rhoStar*vL
    vmovsd  %xmm3, 24(%rsp)        # rhoStar*wL
    vmovsd  %xmm4, 32(%rsp)        # E_star

    # Compute flux = physical_left + SL*(star - conserved_left)
    movq    %r10, %rax
    imulq   $5, %rax

    # Component 0: mass
    vmovsd  (%r14,%r11,8), %xmm0   # rhoL
    vmulsd  %xmm1, %xmm0, %xmm1    # rhoL*uL (physL0)
    vmovsd  0(%rsp), %xmm5         # rhoStar
    vsubsd  %xmm0, %xmm5, %xmm5    # rhoStar - rhoL
    vmulsd  %xmm13, %xmm5, %xmm5   # SL * diff
    vaddsd  %xmm5, %xmm1, %xmm1    # flux0
    vmovsd  %xmm1, (%rbx,%rax,8)

    # Component 1: x-momentum
    vmovsd  (%r14,%r11,8), %xmm0   # rhoL
    vmulsd  %xmm1, %xmm1, %xmm1    # uL^2
    vmulsd  %xmm0, %xmm1, %xmm1    # rhoL*uL^2
    vmovsd  32(%r14,%r11,8), %xmm2 # pL
    vaddsd  %xmm2, %xmm1, %xmm1    # physL1
    vmovsd  8(%rsp), %xmm5         # rhoStar*qs
    vmovsd  (%r14,%r11,8), %xmm0
    vmulsd  %xmm16, %xmm0, %xmm0   # U_L1 = rhoL*uL (need uL, xmm16 has been clobbered, use xmm1)
    # Reload uL
    vmovsd  8(%r14,%r11,8), %xmm16 # uL
    vmovsd  (%r14,%r11,8), %xmm0   # rhoL
    vmulsd  %xmm16, %xmm0, %xmm0   # U_L1
    vsubsd  %xmm0, %xmm5, %xmm5    # diff
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rbx,%rax,8)

    # Component 2: y-momentum
    vmovsd  (%r14,%r11,8), %xmm0
    vmovsd  8(%r14,%r11,8), %xmm16 # uL
    vmulsd  %xmm16, %xmm0, %xmm1   # rhoL*uL
    vmovsd  16(%r14,%r11,8), %xmm2 # vL
    vmulsd  %xmm2, %xmm1, %xmm1    # physL2
    vmovsd  16(%rsp), %xmm5        # rhoStar*vL
    vmovsd  (%r14,%r11,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0    # U_L2 = rhoL*vL
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, 16(%rbx,%rax,8)

    # Component 3: z-momentum
    vmovsd  (%r14,%r11,8), %xmm0
    vmovsd  8(%r14,%r11,8), %xmm16 # uL
    vmulsd  %xmm16, %xmm0, %xmm1   # rhoL*uL
    vmovsd  24(%r14,%r11,8), %xmm2 # wL
    vmulsd  %xmm2, %xmm1, %xmm1    # physL3
    vmovsd  24(%rsp), %xmm5        # rhoStar*wL
    vmovsd  (%r14,%r11,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0    # U_L3 = rhoL*wL
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, 24(%rbx,%rax,8)

    # Component 4: energy
    # Recompute E_L
    vmovsd  (%r14,%r11,8), %xmm0   # rhoL
    vmovsd  8(%r14,%r11,8), %xmm16 # uL
    vmovsd  16(%r14,%r11,8), %xmm2 # vL
    vmovsd  24(%r14,%r11,8), %xmm3 # wL
    vmulsd  %xmm16, %xmm16, %xmm1
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   .Lhalf(%rip), %xmm5
    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  48(%r14,%r11,8), %xmm5 # eiL
    vaddsd  %xmm5, %xmm1, %xmm1    # E_L
    vmovsd  32(%r14,%r11,8), %xmm5 # pL
    vaddsd  %xmm5, %xmm1, %xmm1    # E_L + pL
    vmulsd  %xmm16, %xmm1, %xmm1   # physL4
    vmovsd  32(%rsp), %xmm5        # E_star
    vsubsd  %xmm1, %xmm5, %xmm5    # E_star - E_L
    # We need E_L, not physL4. Let's recompute E_L properly
    vmovsd  (%r14,%r11,8), %xmm0   # rhoL
    vmovsd  8(%r14,%r11,8), %xmm16 # uL
    vmovsd  16(%r14,%r11,8), %xmm2 # vL
    vmovsd  24(%r14,%r11,8), %xmm3 # wL
    vmulsd  %xmm16, %xmm16, %xmm1
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   .Lhalf(%rip), %xmm5
    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  48(%r14,%r11,8), %xmm5 # eiL
    vaddsd  %xmm5, %xmm1, %xmm1    # E_L
    vmovsd  32(%r14,%r11,8), %xmm5 # pL
    vaddsd  %xmm5, %xmm1, %xmm2    # E_L + pL
    vmulsd  %xmm16, %xmm2, %xmm2   # physL4
    vmovsd  32(%rsp), %xmm5        # E_star
    vsubsd  %xmm1, %xmm5, %xmm5    # E_star - E_L
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, 32(%rbx,%rax,8)

    jmp     .Lnext_face

.Lcompute_star_R:
    # Using right state
    vmovsd  24(%rsp), %xmm13       # SR
    vmovsd  32(%rsp), %xmm12       # qs
    vmovsd  40(%rsp), %xmm11       # ps

    # r = (S - uR) / (S - qs)
    vmovsd  %xmm13, %xmm10
    vsubsd  %xmm8, %xmm10, %xmm10  # S - uR
    vmovsd  %xmm13, %xmm9
    vsubsd  %xmm12, %xmm9, %xmm9   # S - qs
    vdivsd  %xmm9, %xmm10, %xmm10  # r

    # Star density = rhoR * r
    vmulsd  %xmm7, %xmm10, %xmm0   # rhoStar

    # Compute E_R
    vmulsd  %xmm8, %xmm8, %xmm9    # uR^2
    vmulsd  %xmm9, %xmm9, %xmm14   # vR^2
    vaddsd  %xmm14, %xmm9, %xmm9
    vmulsd  %xmm10, %xmm10, %xmm14 # wR^2
    vaddsd  %xmm14, %xmm9, %xmm9
    vmovsd  (%r13,%r9,8), %xmm14   # rhoR
    vmulsd  %xmm14, %xmm9, %xmm9   # rhoR*sum
    movsd   .Lhalf(%rip), %xmm14
    vmulsd  %xmm14, %xmm9, %xmm9   # 0.5*...
    vaddsd  %xmm13, %xmm9, %xmm9   # + eiR -> E_R (but xmm13 is SR now, need eiR)
    vmovsd  48(%r13,%r9,8), %xmm14 # eiR
    vaddsd  %xmm14, %xmm9, %xmm9   # E_R

    # Star momentum components
    vmulsd  %xmm12, %xmm0, %xmm1   # rhoStar * qs
    vmulsd  %xmm0, %xmm9, %xmm2    # rhoStar * vR (xmm9 clobbered, need reload)
    vmovsd  16(%r13,%r9,8), %xmm2  # vR
    vmulsd  %xmm0, %xmm2, %xmm2    # rhoStar * vR
    vmovsd  24(%r13,%r9,8), %xmm3  # wR
    vmulsd  %xmm0, %xmm3, %xmm3    # rhoStar * wR

    # Star energy = E_R * r + (ps*qs - pR*uR)/(S-qs)
    vmulsd  %xmm10, %xmm9, %xmm4   # E_R * r
    vmulsd  %xmm12, %xmm11, %xmm5  # ps*qs
    vmovsd  32(%r13,%r9,8), %xmm14 # pR
    vmulsd  %xmm8, %xmm14, %xmm14  # pR*uR
    vsubsd  %xmm14, %xmm5, %xmm5   # ps*qs - pR*uR
    vmovsd  %xmm13, %xmm14
    vsubsd  %xmm12, %xmm14, %xmm14 # S - qs
    vdivsd  %xmm14, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4    # E_star

    # Save star state to stack
    vmovsd  %xmm0, 0(%rsp)         # rhoStar
    vmovsd  %xmm1, 8(%rsp)         # rhoStar*qs
    vmovsd  %xmm2, 16(%rsp)        # rhoStar*vR
    vmovsd  %xmm3, 24(%rsp)        # rhoStar*wR
    vmovsd  %xmm4, 32(%rsp)        # E_star

    # Compute flux = physical_right + SR*(star - conserved_right)
    movq    %r10, %rax
    imulq   $5, %rax

    # Component 0
    vmovsd  (%r13,%r9,8), %xmm0    # rhoR
    vmulsd  %xmm8, %xmm0, %xmm1    # rhoR*uR (physR0)
    vmovsd  0(%rsp), %xmm5         # rhoStar
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax,8)

    # Component 1
    vmovsd  (%r13,%r9,8), %xmm0
    vmulsd  %xmm8, %xmm8, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1    # rhoR*uR^2
    vmovsd  32(%r13,%r9,8), %xmm2 # pR
    vaddsd  %xmm2, %xmm1, %xmm1    # physR1
    vmovsd  8(%rsp), %xmm5         # rhoStar*qs
    vmovsd  (%r13,%r9,8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0    # U_R1 = rhoR*uR
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rbx,%rax,8)

    # Component 2
    vmovsd  (%r13,%r9,8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm1    # rhoR*uR
    vmovsd  16(%r13,%r9,8), %xmm2 # vR
    vmulsd  %xmm2, %xmm1, %xmm1    # physR2
    vmovsd  16(%rsp), %xmm5        # rhoStar*vR
    vmovsd  (%r13,%r9,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0    # U_R2 = rhoR*vR
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, 16(%rbx,%rax,8)

    # Component 3
    vmovsd  (%r13,%r9,8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm1    # rhoR*uR
    vmovsd  24(%r13,%r9,8), %xmm2 # wR
    vmulsd  %xmm2, %xmm1, %xmm1    # physR3
    vmovsd  24(%rsp), %xmm5        # rhoStar*wR
    vmovsd  (%r13,%r9,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0    # U_R3 = rhoR*wR
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, 24(%rbx,%rax,8)

    # Component 4
    # Recompute E_R
    vmovsd  (%r13,%r9,8), %xmm0    # rhoR
    vmovsd  8(%r13,%r9,8), %xmm16  # uR
    vmovsd  16(%r13,%r9,8), %xmm2  # vR
    vmovsd  24(%r13,%r9,8), %xmm3  # wR
    vmulsd  %xmm16, %xmm16, %xmm1
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   .Lhalf(%rip), %xmm5
    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  48(%r13,%r9,8), %xmm5 # eiR
    vaddsd  %xmm5, %xmm1, %xmm1    # E_R
    vmovsd  32(%r13,%r9,8), %xmm5 # pR
    vaddsd  %xmm5, %xmm1, %xmm2    # E_R + pR
    vmulsd  %xmm16, %xmm2, %xmm2   # physR4
    vmovsd  32(%rsp), %xmm5        # E_star
    vsubsd  %xmm1, %xmm5, %xmm5    # E_star - E_R
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, 32(%rbx,%rax,8)

    jmp     .Lnext_face

.Luse_HLLE:
    vmovsd  16(%rsp), %xmm14       # SL
    vmovsd  24(%rsp), %xmm13       # SR

    # if SL > 0: left flux
    vxorpd  %xmm12, %xmm12, %xmm12
    vcomisd %xmm12, %xmm14
    jbe     .LHL_SL_nonpos
    jmp     .Lwrite_left_flux

.LHL_SL_nonpos:
    # if SR < 0: right flux
    vcomisd %xmm13, %xmm12
    jae     .LHL_SR_neg

    # HLLE formula: flux = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L))/(SR-SL)
    # Compute and store physical fluxes and conserved vectors
    movq    %r10, %rax
    imulq   $5, %rax

    # Compute left physical flux and conserved
    # F_L0 = rhoL*uL, U_L0 = rhoL
    vmovsd  (%r14,%r11,8), %xmm0   # rhoL
    vmovsd  8(%r14,%r11,8), %xmm1  # uL
    vmulsd  %xmm1, %xmm0, %xmm2    # F_L0
    vmovsd  %xmm2, 0(%rsp)         # store F_L0
    vmovsd  %xmm0, 40(%rsp)        # store U_L0

    # F_L1 = rhoL*uL^2+pL, U_L1 = rhoL*uL
    vmulsd  %xmm1, %xmm1, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  32(%r14,%r11,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2    # F_L1
    vmovsd  %xmm2, 8(%rsp)
    vmulsd  %xmm1, %xmm0, %xmm2    # U_L1
    vmovsd  %xmm2, 48(%rsp)

    # F_L2 = rhoL*uL*vL, U_L2 = rhoL*vL
    vmovsd  16(%r14,%r11,8), %xmm2 # vL
    vmulsd  %xmm1, %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4    # F_L2
    vmovsd  %xmm4, 16(%rsp)
    vmulsd  %xmm2, %xmm0, %xmm4    # U_L2
    vmovsd  %xmm4, 56(%rsp)

    # F_L3 = rhoL*uL*wL, U_L3 = rhoL*wL
    vmovsd  24(%r14,%r11,8), %xmm2 # wL
    vmulsd  %xmm1, %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4    # F_L3
    vmovsd  %xmm4, 24(%rsp)
    vmulsd  %xmm2, %xmm0, %xmm4    # U_L3
    vmovsd  %xmm4, 64(%rsp)

    # F_L4 = (E_L+pL)*uL, U_L4 = E_L
    vmulsd  %xmm1, %xmm1, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  24(%r14,%r11,8), %xmm5 # wL
    vmulsd  %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    movsd   .Lhalf(%rip), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    vmovsd  48(%r14,%r11,8), %xmm6 # eiL
    vaddsd  %xmm6, %xmm4, %xmm4    # E_L
    vmovsd  %xmm4, 72(%rsp)        # U_L4
    vmovsd  32(%r14,%r11,8), %xmm6 # pL
    vaddsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4    # F_L4
    vmovsd  %xmm4, 32(%rsp)

    # Compute right physical flux and conserved
    vmovsd  (%r13,%r9,8), %xmm0    # rhoR
    vmovsd  8(%r13,%r9,8), %xmm1   # uR
    vmulsd  %xmm1, %xmm0, %xmm2    # F_R0
    vmovsd  %xmm2, 80(%rsp)
    vmovsd  %xmm0, 120(%rsp)       # U_R0

    vmulsd  %xmm1, %xmm1, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  32(%r13,%r9,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2    # F_R1
    vmovsd  %xmm2, 88(%rsp)
    vmulsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, 128(%rsp)       # U_R1

    vmovsd  16(%r13,%r9,8), %xmm2 # vR
    vmulsd  %xmm1, %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4    # F_R2
    vmovsd  %xmm4, 96(%rsp)
    vmulsd  %xmm2, %xmm0, %xmm4
    vmovsd  %xmm4, 136(%rsp)       # U_R2

    vmovsd  24(%r13,%r9,8), %xmm2 # wR
    vmulsd  %xmm1, %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4    # F_R3
    vmovsd  %xmm4, 104(%rsp)
    vmulsd  %xmm2, %xmm0, %xmm4
    vmovsd  %xmm4, 144(%rsp)       # U_R3

    vmulsd  %xmm1, %xmm1, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  24(%r13,%r9,8), %xmm5 # wR
    vmulsd  %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    movsd   .Lhalf(%rip), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm4
    vmovsd  48(%r13,%r9,8), %xmm6 # eiR
    vaddsd  %xmm6, %xmm4, %xmm4    # E_R
    vmovsd  %xmm4, 152(%rsp)       # U_R4
    vmovsd  32(%r13,%r9,8), %xmm6 # pR
    vaddsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4    # F_R4
    vmovsd  %xmm4, 112(%rsp)

    # Now compute HLLE flux for each component
    # flux = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L))/(SR-SL)
    vmovsd  16(%rsp), %xmm14       # SL
    vmovsd  24(%rsp), %xmm13       # SR
    vmovsd  %xmm13, %xmm0
    vsubsd  %xmm14, %xmm0, %xmm0   # denominator SR-SL

    # Component 0
    vmovsd  0(%rsp), %xmm1         # F_L0
    vmovsd  80(%rsp), %xmm2        # F_R0
    vmovsd  40(%rsp), %xmm3        # U_L0
    vmovsd  120(%rsp), %xmm4       # U_R0
    vmulsd  %xmm13, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm14, %xmm5
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax,8)

    # Component 1
    vmovsd  8(%rsp), %xmm1         # F_L1
    vmovsd  88(%rsp), %xmm2        # F_R1
    vmovsd  48(%rsp), %xmm3        # U_L1
    vmovsd  128(%rsp), %xmm4       # U_R1
    vmulsd  %xmm13, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm14, %xmm5
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rbx,%rax,8)

    # Component 2
    vmovsd  16(%rsp), %xmm1        # F_L2
    vmovsd  96(%rsp), %xmm2        # F_R2
    vmovsd  56(%rsp), %xmm3        # U_L2
    vmovsd  136(%rsp), %xmm4       # U_R2
    vmulsd  %xmm13, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm14, %xmm5
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 16(%rbx,%rax,8)

    # Component 3
    vmovsd  24(%rsp), %xmm1        # F_L3
    vmovsd  104(%rsp), %xmm2       # F_R3
    vmovsd  64(%rsp), %xmm3        # U_L3
    vmovsd  144(%rsp), %xmm4       # U_R3
    vmulsd  %xmm13, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm14, %xmm5
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 24(%rbx,%rax,8)

    # Component 4
    vmovsd  32(%rsp), %xmm1        # F_L4
    vmovsd  112(%rsp), %xmm2       # F_R4
    vmovsd  72(%rsp), %xmm3        # U_L4
    vmovsd  152(%rsp), %xmm4       # U_R4
    vmulsd  %xmm13, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm14, %xmm5
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rbx,%rax,8)

    jmp     .Lnext_face

.LHL_SR_neg:
    jmp     .Lwrite_right_flux

.Lwrite_left_flux:
    movq    %r10, %rax
    imulq   $5, %rax

    vmovsd  (%r14,%r11,8), %xmm0   # rhoL
    vmovsd  8(%r14,%r11,8), %xmm1  # uL
    vmulsd  %xmm1, %xmm0, %xmm2    # flux0
    vmovsd  %xmm2, (%rbx,%rax,8)

    vmulsd  %xmm1, %xmm1, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  32(%r14,%r11,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2    # flux1
    vmovsd  %xmm2, 8(%rbx,%rax,8)

    vmovsd  16(%r14,%r11,8), %xmm2 # vL
    vmulsd  %xmm1, %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4    # flux2
    vmovsd  %xmm4, 16(%rbx,%rax,8)

    vmovsd  24(%r14,%r11,8), %xmm2 # wL
    vmulsd  %xmm1, %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4    # flux3
    vmovsd  %xmm4, 24(%rbx,%rax,8)

    # Compute E_L for flux4
    vmulsd  %xmm1, %xmm1, %xmm4
    vmovsd  16(%r14,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  24(%r14,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    movsd   .Lhalf(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmovsd  48(%r14,%r11,8), %xmm5 # eiL
    vaddsd  %xmm5, %xmm4, %xmm4    # E_L
    vmovsd  32(%r14,%r11,8), %xmm5 # pL
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4    # flux4
    vmovsd  %xmm4, 32(%rbx,%rax,8)

    jmp     .Lnext_face

.Lwrite_right_flux:
    movq    %r10, %rax
    imulq   $5, %rax

    vmovsd  (%r13,%r9,8), %xmm0    # rhoR
    vmovsd  8(%r13,%r9,8), %xmm1   # uR
    vmulsd  %xmm1, %xmm0, %xmm2    # flux0
    vmovsd  %xmm2, (%rbx,%rax,8)

    vmulsd  %xmm1, %xmm1, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  32(%r13,%r9,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2    # flux1
    vmovsd  %xmm2, 8(%rbx,%rax,8)

    vmovsd  16(%r13,%r9,8), %xmm2 # vR
    vmulsd  %xmm1, %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4    # flux2
    vmovsd  %xmm4, 16(%rbx,%rax,8)

    vmovsd  24(%r13,%r9,8), %xmm2 # wR
    vmulsd  %xmm1, %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4    # flux3
    vmovsd  %xmm4, 24(%rbx,%rax,8)

    # Compute E_R for flux4
    vmulsd  %xmm1, %xmm1, %xmm4
    vmovsd  16(%r13,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  24(%r13,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    movsd   .Lhalf(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmovsd  48(%r13,%r9,8), %xmm5 # eiR
    vaddsd  %xmm5, %xmm4, %xmm4    # E_R
    vmovsd  32(%r13,%r9,8), %xmm5 # pR
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4    # flux4
    vmovsd  %xmm4, 32(%rbx,%rax,8)

    jmp     .Lnext_face

.Lzero_flux:
    movq    %r10, %rax
    imulq   $5, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    vmovsd  %xmm0, 8(%rbx,%rax,8)
    vmovsd  %xmm0, 16(%rbx,%rax,8)
    vmovsd  %xmm0, 24(%rbx,%rax,8)
    vmovsd  %xmm0, 32(%rbx,%rax,8)
    jmp     .Lnext_face

.Lnext_face:
    incq    %r10
    jmp     .Lface_loop

.Lend:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lhalf: .double 0.5
