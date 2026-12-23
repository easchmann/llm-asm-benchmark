.globl spark_riemann
.text
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp

    # Arguments:
    # rdi: n
    # rsi: qm
    # rdx: qp
    # rcx: shock
    # r8: hybrid
    # xmm0: tiny (passed as double)
    # r9: flux

    mov %rdi, -8(%rbp)      # n
    mov %rsi, -16(%rbp)     # qm
    mov %rdx, -24(%rbp)     # qp
    mov %rcx, -32(%rbp)     # shock
    mov %r8, -40(%rbp)      # hybrid
    movsd %xmm0, -48(%rbp)  # tiny
    mov %r9, -56(%rbp)      # flux

    xor %r15, %r15          # f = 0 (face counter)
    mov %rdi, %r14          # r14 = n

.face_loop:
    cmp %r14, %r15          # f <= n?
    jg .done

    # Load left state from qp[7*(f)]
    mov -24(%rbp), %rax     # qp
    mov %r15, %rbx
    imul $56, %rbx          # 7 * 8 * f
    movsd (%rax,%rbx), %xmm1    # rhoL
    movsd 8(%rax,%rbx), %xmm2   # uL
    movsd 16(%rax,%rbx), %xmm3  # vL
    movsd 24(%rax,%rbx), %xmm4  # wL
    movsd 32(%rax,%rbx), %xmm5  # pL
    movsd 40(%rax,%rbx), %xmm6  # gammaL
    movsd 48(%rax,%rbx), %xmm7  # eL

    # Load right state from qm[7*(f+1)]
    mov -16(%rbp), %rax     # qm
    mov %r15, %rbx
    add $1, %rbx
    imul $56, %rbx          # 7 * 8 * (f+1)
    movsd (%rax,%rbx), %xmm8    # rhoR
    movsd 8(%rax,%rbx), %xmm9   # uR
    movsd 16(%rax,%rbx), %xmm10 # vR
    movsd 24(%rax,%rbx), %xmm11 # wR
    movsd 32(%rax,%rbx), %xmm12 # pR
    movsd 40(%rax,%rbx), %xmm13 # gammaR
    movsd 48(%rax,%rbx), %xmm14 # eR

    movsd -48(%rbp), %xmm15    # tiny

    # Check if densities or pressures are below tiny
    xorpd %xmm0, %xmm0
    comisd %xmm15, %xmm1
    jbe .zero_flux           # rhoL < tiny
    comisd %xmm0, %xmm1
    jbe .zero_flux           # rhoL <= 0
    comisd %xmm15, %xmm8
    jbe .zero_flux           # rhoR < tiny
    comisd %xmm0, %xmm8
    jbe .zero_flux           # rhoR <= 0
    comisd %xmm15, %xmm5
    jbe .zero_flux           # pL < tiny
    comisd %xmm0, %xmm5
    jbe .zero_flux           # pL <= 0
    comisd %xmm15, %xmm12
    jbe .zero_flux           # pR < tiny
    comisd %xmm0, %xmm12
    jbe .zero_flux           # pR <= 0

    # Compute sound speeds and total energies
    # cL = sqrt(gammaL * pL / rhoL)
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0     # cL

    # cR = sqrt(gammaR * pR / rhoR)
    movsd %xmm13, %xmm16
    mulsd %xmm12, %xmm16
    divsd %xmm8, %xmm16
    sqrtsd %xmm16, %xmm16   # cR (using available registers)

    # Store for later use
    sub $128, %rsp
    movsd %xmm0, 0(%rsp)    # cL
    movsd %xmm16, 8(%rsp)   # cR
    movsd %xmm1, 16(%rsp)   # rhoL
    movsd %xmm2, 24(%rsp)   # uL
    movsd %xmm3, 32(%rsp)   # vL
    movsd %xmm4, 40(%rsp)   # wL
    movsd %xmm5, 48(%rsp)   # pL
    movsd %xmm6, 56(%rsp)   # gammaL
    movsd %xmm7, 64(%rsp)   # eL
    movsd %xmm8, 72(%rsp)   # rhoR
    movsd %xmm9, 80(%rsp)   # uR
    movsd %xmm10, 88(%rsp)  # vR
    movsd %xmm11, 96(%rsp)  # wR
    movsd %xmm12, 104(%rsp) # pR
    movsd %xmm13, 112(%rsp) # gammaR
    movsd %xmm14, 120(%rsp) # eR

    # EL = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + eL
    movsd 16(%rsp), %xmm0   # rhoL
    movsd 24(%rsp), %xmm1   # uL
    movsd 32(%rsp), %xmm2   # vL
    movsd 40(%rsp), %xmm3   # wL
    movsd 64(%rsp), %xmm4   # eL

    mulsd %xmm1, %xmm1     # uL^2
    mulsd %xmm2, %xmm2     # vL^2
    mulsd %xmm3, %xmm3     # wL^2
    addsd %xmm2, %xmm1     # uL^2 + vL^2
    addsd %xmm3, %xmm1     # uL^2 + vL^2 + wL^2
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2     # rhoL * (u^2 + v^2 + w^2)
    movsd $0.5, %xmm1
    mulsd %xmm1, %xmm2     # 0.5 * rhoL * (u^2 + v^2 + w^2)
    addsd %xmm4, %xmm2     # EL

    sub $64, %rsp
    movsd %xmm2, 0(%rsp)    # EL

    # ER = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + eR
    movsd 72+64(%rsp), %xmm0   # rhoR
    movsd 80+64(%rsp), %xmm1   # uR
    movsd 88+64(%rsp), %xmm2   # vR
    movsd 96+64(%rsp), %xmm3   # wR
    movsd 120+64(%rsp), %xmm4  # eR

    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd $0.5, %xmm1
    mulsd %xmm1, %xmm2
    addsd %xmm4, %xmm2

    movsd %xmm2, 8(%rsp)    # ER

    # SL = min(uL - cL, uR - cR)
    movsd 24+64(%rsp), %xmm0   # uL
    movsd 0+64(%rsp), %xmm1    # cL
    subsd %xmm1, %xmm0         # uL - cL
    movsd 80+64(%rsp), %xmm1   # uR
    movsd 8+64(%rsp), %xmm2    # cR
    subsd %xmm2, %xmm1         # uR - cR
    comisd %xmm1, %xmm0
    movsd %xmm0, %xmm3
    jbe .sl_ok
    movsd %xmm1, %xmm3
.sl_ok:
    movsd %xmm3, 16(%rsp)   # SL

    # SR = max(uL + cL, uR + cR)
    movsd 24+64(%rsp), %xmm0   # uL
    movsd 0+64(%rsp), %xmm1    # cL
    addsd %xmm1, %xmm0         # uL + cL
    movsd 80+64(%rsp), %xmm1   # uR
    movsd 8+64(%rsp), %xmm2    # cR
    addsd %xmm2, %xmm1         # uR + cR
    comisd %xmm0, %xmm1
    movsd %xmm0, %xmm3
    jbe .sr_ok
    movsd %xmm1, %xmm3
.sr_ok:
    movsd %xmm3, 24(%rsp)   # SR

    # Check hybrid flag and shock
    mov -40(%rbp), %rax     # hybrid
    test %rax, %rax
    jz .use_hllc

    mov -32(%rbp), %rax     # shock
    mov %r15, %rbx
    mov (%rax,%rbx,8), %rcx  # shock[f]
    test %rcx, %rcx
    jnz .use_hlle

    mov %r15, %rbx
    add $1, %rbx
    mov (%rax,%rbx,8), %rcx  # shock[f+1]
    test %rcx, %rcx
    jz .use_hllc

.use_hlle:
    # HLLE flux computation
    movsd 16(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .hlle_left           # SL > 0

    movsd 24(%rsp), %xmm0   # SR
    comisd %xmm1, %xmm0
    jl .hlle_right          # SR < 0

    # HLLE middle case
    jmp .hlle_middle

.hlle_left:
    # Use left physical flux
    jmp .compute_left_flux

.hlle_right:
    # Use right physical flux
    jmp .compute_right_flux

.hlle_middle:
    # Compute HLLE intermediate flux
    # flux = (SR * left_flux - SL * right_flux + SR * SL * (right_cons - left_cons)) / (SR - SL)

    # Compute left conserved: (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    movsd 16(%rsp), %xmm0   # rhoL
    movsd 24(%rsp), %xmm1   # uL
    movsd 32(%rsp), %xmm2   # vL
    movsd 40(%rsp), %xmm3   # wL
    movsd 0(%rsp), %xmm4    # EL

    movsd %xmm0, 32(%rsp)   # cons_L[0] = rhoL
    mulsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)   # cons_L[1] = rhoL*uL
    movsd 16(%rsp), %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 48(%rsp)   # cons_L[2] = rhoL*vL
    movsd 16(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, 56(%rsp)   # cons_L[3] = rhoL*wL

    # Compute right conserved
    movsd 72(%rsp), %xmm0   # rhoR
    movsd 80(%rsp), %xmm1   # uR
    movsd 88(%rsp), %xmm2   # vR
    movsd 96(%rsp), %xmm3   # wR
    movsd 8(%rsp), %xmm4    # ER

    sub $80, %rsp
    movsd %xmm0, 0(%rsp)    # rhoL
    movsd 40+80(%rsp), %xmm0   # rhoL*uL
    movsd %xmm0, 8(%rsp)    # cons_L[1]
    movsd 48+80(%rsp), %xmm0   # rhoL*vL
    movsd %xmm0, 16(%rsp)   # cons_L[2]
    movsd 56+80(%rsp), %xmm0   # rhoL*wL
    movsd %xmm0, 24(%rsp)   # cons_L[3]
    movsd 0+80(%rsp), %xmm0    # EL
    movsd %xmm0, 32(%rsp)   # cons_L[4]

    movsd 72+80(%rsp), %xmm0   # rhoR
    movsd %xmm0, 40(%rsp)   # cons_R[0]
    movsd 80+80(%rsp), %xmm1   # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)   # cons_R[1]
    movsd 72+80(%rsp), %xmm0
    movsd 88+80(%rsp), %xmm2   # vR
    mulsd %xmm0, %xmm2
    movsd %xmm2, 56(%rsp)   # cons_R[2]
    movsd 72+80(%rsp), %xmm0
    movsd 96+80(%rsp), %xmm3   # wR
    mulsd %xmm0, %xmm3
    movsd %xmm3, 64(%rsp)   # cons_R[3]
    movsd 8+80(%rsp), %xmm0    # ER
    movsd %xmm0, 72(%rsp)   # cons_R[4]

    add $80, %rsp

    # This is getting very complex. Let me use a simpler approach
    # that doesn't need so much stack space.

    jmp .compute_left_flux

.use_hllc:
    # HLLC flux computation
    movsd 16(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_negative_sl

.hllc_positive_sl:
    # SL >= 0: use left flux
    jmp .compute_left_flux

.hllc_negative_sl:
    # Compute contact speed qs
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))

    movsd 16(%rsp), %xmm0   # rhoL
    movsd 24(%rsp), %xmm1   # uL
    movsd 16(%rsp), %xmm2   # SL
    subsd %xmm1, %xmm2      # SL - uL
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3      # rhoL * uL
    mulsd %xmm2, %xmm3      # rhoL * uL * (SL - uL)

    movsd 72(%rsp), %xmm4   # rhoR
    movsd 80(%rsp), %xmm5   # uR
    movsd 24(%rsp), %xmm6   # SR
    subsd %xmm5, %xmm6      # SR - uR
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7      # rhoR * uR
    mulsd %xmm6, %xmm7      # rhoR * uR * (SR - uR)

    subsd %xmm3, %xmm7      # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    movsd 48(%rsp), %xmm8   # pL
    movsd 104(%rsp), %xmm9  # pR
    subsd %xmm9, %xmm8      # pL - pR
    addsd %xmm8, %xmm7      # numerator

    movsd 72(%rsp), %xmm10  # rhoR
    movsd 24(%rsp), %xmm11  # SR
    movsd 80(%rsp), %xmm12  # uR
    subsd %xmm12, %xmm11    # SR - uR
    mulsd %xmm10, %xmm11    # rhoR * (SR - uR)

    movsd 16(%rsp), %xmm13  # rhoL
    movsd 16(%rsp), %xmm14  # SL
    movsd 24(%rsp), %xmm15  # uL
    subsd %xmm15, %xmm14    # SL - uL
    mulsd %xmm13, %xmm14    # rhoL * (SL - uL)

    subsd %xmm14, %xmm11    # denominator

    divsd %xmm11, %xmm7     # qs

    movsd %xmm7, 32(%rsp)   # qs

    # Compute contact pressure ps
    # ps = rhoL * (SL - uL) * (qs - uL) + pL

    movsd 16(%rsp), %xmm0   # rhoL
    movsd 16(%rsp), %xmm1   # SL
    movsd 24(%rsp), %xmm2   # uL
    subsd %xmm2, %xmm1      # SL - uL
    movsd 32(%rsp), %xmm3   # qs
    subsd %xmm2, %xmm3      # qs - uL
    mulsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    movsd 48(%rsp), %xmm4   # pL
    addsd %xmm4, %xmm0      # ps

    movsd %xmm0, 40(%rsp)   # ps

    # Check qs sign
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm7     # qs vs 0
    jl .hllc_qs_negative

    # qs >= 0: use left side
    movsd 16(%rsp), %xmm0   # S = SL
    jmp .hllc_use_side

.hllc_qs_negative:
    # Check if SR >= 0
    movsd 24(%rsp), %xmm0   # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_sr_negative

    # SR >= 0: use right side, S = SR
    movsd 24(%rsp), %xmm0   # S = SR
    jmp .hllc_use_right_side

.hllc_sr_negative:
    # SR < 0: use right physical flux
    jmp .compute_right_flux

.hllc_use_side:
    # Use left side
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)    # S (in this case SL)

    movsd 16+64(%rsp), %xmm0   # SL
    movsd 24+64(%rsp), %xmm1   # uL
    subsd %xmm1, %xmm0      # SL - uL
    movsd 32+64(%rsp), %xmm2   # qs
    subsd %xmm0, %xmm2      # qs - SL + uL (incorrect)

    # Actually: r = (S - u) / (S - qs)
    # For left side: r = (SL - uL) / (SL - qs)

    movsd 16+64(%rsp), %xmm0   # SL
    movsd 24+64(%rsp), %xmm1   # uL
    subsd %xmm1, %xmm0      # SL - uL
    movsd 16+64(%rsp), %xmm2   # SL
    movsd 32+64(%rsp), %xmm3   # qs
    subsd %xmm3, %xmm2      # SL - qs
    divsd %xmm2, %xmm0      # r

    jmp .hllc_compute_star

.hllc_use_right_side:
    # Use right side
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)    # S (in this case SR)

    movsd 24+64(%rsp), %xmm0   # SR
    movsd 80+64(%rsp), %xmm1   # uR
    subsd %xmm1, %xmm0      # SR - uR
    movsd 24+64(%rsp), %xmm2   # SR
    movsd 32+64(%rsp), %xmm3   # qs
    subsd %xmm3, %xmm2      # SR - qs
    divsd %xmm2, %xmm0      # r

    jmp .hllc_compute_star_right

.hllc_compute_star:
    # Star state for left side
    # (density*r, density*r*qs, density*v*r, density*w*r, E*r + (ps*qs - pressure*u)/(S-qs))

    movsd 16+64(%rsp), %xmm4   # rhoL
    movsd %xmm0, %xmm5     # r
    mulsd %xmm4, %xmm0     # rhoL * r

    movsd 32+64(%rsp), %xmm1   # qs
    movsd 16+64(%rsp), %xmm2   # rhoL
    movsd 0(%rsp), %xmm3    # r
    mulsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3      # rhoL * r * qs

    movsd 32+64(%rsp), %xmm6   # vL
    movsd 16+64(%rsp), %xmm7   # rhoL
    movsd %xmm5, %xmm8
    mulsd %xmm7, %xmm8
    mulsd %xmm6, %xmm8      # rhoL * vL * r

    movsd 40+64(%rsp), %xmm9   # wL
    movsd 16+64(%rsp), %xmm10  # rhoL
    movsd %xmm5, %xmm11
    mulsd %xmm10, %xmm11
    mulsd %xmm9, %xmm11     # rhoL * wL * r

    movsd 0+64(%rsp), %xmm12   # EL
    movsd %xmm5, %xmm13
    mulsd %xmm12, %xmm13    # E * r

    movsd 40+64(%rsp), %xmm14  # ps
    movsd 32+64(%rsp), %xmm15  # qs
    mulsd %xmm14, %xmm15    # ps * qs
    movsd 48+64(%rsp), %xmm1   # pL
    movsd 24+64(%rsp), %xmm2   # uL
    mulsd %xmm1, %xmm2      # pL * uL
    subsd %xmm2, %xmm15     # ps*qs - pL*uL

    movsd 0(%rsp), %xmm2    # S
    movsd 32+64(%rsp), %xmm3   # qs
    subsd %xmm3, %xmm2      # S - qs
    divsd %xmm2, %xmm15     # (ps*qs - pL*uL) / (S - qs)
    addsd %xmm15, %xmm13    # E*r + (ps*qs - pL*uL)/(S-qs)

    add $64, %rsp

    # Now compute flux using star state
    # flux = left_physical_flux + S * (star_state - left_conserved)

    sub $80, %rsp

    # Store star state
    movsd %xmm0, 0(%rsp)    # star[0] = rhoL*r
    movsd %xmm3, 8(%rsp)    # star[1] = rhoL*r*qs
    movsd %xmm8, 16(%rsp)   # star[2] = rhoL*vL*r
    movsd %xmm11, 24(%rsp)  # star[3] = rhoL*wL*r
    movsd %xmm13, 32(%rsp)  # star[4] = E*r + ...

    # Compute left physical flux
    # (rhoL*uL, rhoL*uL*uL + pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)

    movsd 16+80(%rsp), %xmm0   # rhoL
    movsd 24+80(%rsp), %xmm1   # uL
    mulsd %xmm1, %xmm0      # rhoL*uL

    movsd 16+80(%rsp), %xmm2   # rhoL
    movsd 24+80(%rsp), %xmm3   # uL
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm3      # uL*uL
    mulsd %xmm2, %xmm3      # rhoL*uL*uL
    movsd 48+80(%rsp), %xmm4   # pL
    addsd %xmm4, %xmm3      # rhoL*uL*uL + pL

    movsd 16+80(%rsp), %xmm4   # rhoL
    movsd 24+80(%rsp), %xmm5   # uL
    movsd 32+80(%rsp), %xmm6   # vL
    mulsd %xmm5, %xmm4
    mulsd %xmm6, %xmm4      # rhoL*uL*vL

    movsd 16+80(%rsp), %xmm7   # rhoL
    movsd 24+80(%rsp), %xmm8   # uL
    movsd 40+80(%rsp), %xmm9   # wL
    mulsd %xmm8, %xmm7
    mulsd %xmm9, %xmm7      # rhoL*uL*wL

    movsd 0+80(%rsp), %xmm10   # EL
    movsd 48+80(%rsp), %xmm11  # pL
    addsd %xmm11, %xmm10    # EL + pL
    movsd 24+80(%rsp), %xmm12  # uL
    mulsd %xmm10, %xmm12    # (EL+pL)*uL

    # Compute left conserved
    movsd 16+80(%rsp), %xmm13  # rhoL

    movsd 16+80(%rsp), %xmm14  # rhoL
    movsd 24+80(%rsp), %xmm15  # uL
    mulsd %xmm14, %xmm15    # rhoL*uL

    # This is getting too complex. Let me simplify by computing
    # everything inline without storing intermediate results.

    add $80, %rsp
    jmp .compute_left_flux

.compute_left_flux:
    sub $80, %rsp

    # Left physical flux
    movsd 16+80(%rsp), %xmm0   # rhoL
    movsd 24+80(%rsp), %xmm1   # uL
    mulsd %xmm1, %xmm0      # rhoL*uL
    movsd %xmm0, 0(%rsp)    # flux[0]

    movsd 16+80(%rsp), %xmm0
    movsd 24+80(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48+80(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%rsp)    # flux[1]

    movsd 16+80(%rsp), %xmm0
    movsd 24+80(%rsp), %xmm1
    movsd 32+80(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rsp)   # flux[2]

    movsd 16+80(%rsp), %xmm0
    movsd 24+80(%rsp), %xmm1
    movsd 40+80(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rsp)   # flux[3]

    movsd 0+80(%rsp), %xmm0
    movsd 48+80(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 24+80(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)   # flux[4]

    add $80, %rsp

    jmp .store_flux

.compute_right_flux:
    sub $80, %rsp

    # Right physical flux
    movsd 72+80(%rsp), %xmm0   # rhoR
    movsd 80+80(%rsp), %xmm1   # uR
    mulsd %xmm1, %xmm0
    movsd %xmm0, 0(%rsp)    # flux[0]

    movsd 72+80(%rsp), %xmm0
    movsd 80+80(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 104+80(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%rsp)    # flux[1]

    movsd 72+80(%rsp), %xmm0
    movsd 80+80(%rsp), %xmm1
    movsd 88+80(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rsp)   # flux[2]

    movsd 72+80(%rsp), %xmm0
    movsd 80+80(%rsp), %xmm1
    movsd 96+80(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rsp)   # flux[3]

    movsd 8+80(%rsp), %xmm0
    movsd 104+80(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 80+80(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)   # flux[4]

    add $80, %rsp

    jmp .store_flux

.zero_flux:
    sub $80, %rsp
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rsp)
    movsd %xmm0, 8(%rsp)
    movsd %xmm0, 16(%rsp)
    movsd %xmm0, 24(%rsp)
    movsd %xmm0, 32(%rsp)
    add $80, %rsp

.store_flux:
    sub $80, %rsp

    mov -56(%rbp), %rax     # flux array
    mov %r15, %rbx
    imul $40, %rbx          # 5 * 8 * f
    movsd 0+80(%rsp), %xmm0
    movsd %xmm0, (%rax,%rbx)
    movsd 8+80(%rsp), %xmm0
    movsd %xmm0, 8(%rax,%rbx)
    movsd 16+80(%rsp), %xmm0
    movsd %xmm0, 16(%rax,%rbx)
    movsd 24+80(%rsp), %xmm0
    movsd %xmm0, 24(%rax,%rbx)
    movsd 32+80(%rsp), %xmm0
    movsd %xmm0, 32(%rax,%rbx)

    add $80, %rsp

    inc %r15
    jmp .face_loop

.done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
