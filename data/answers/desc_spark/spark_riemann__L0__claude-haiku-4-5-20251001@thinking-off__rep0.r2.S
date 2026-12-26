.global spark_riemann

.section .rodata
.align 8
const_zero: .double 0.0
const_half: .double 0.5

.section .text
.align 16
spark_riemann:
    # Arguments:
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $256, %rsp
    
    # Save arguments
    mov %rdi, %r12               # r12 = n
    mov %rsi, %r13               # r13 = qm
    mov %rdx, %r14               # r14 = qp
    mov %rcx, %r15               # r15 = shock
    mov %r8, %rbx                # rbx = hybrid
    movsd %xmm0, -8(%rbp)        # [rbp-8] = tiny
    mov %r9, %r11                # r11 = flux
    
    xor %r10, %r10               # r10 = f (loop counter)
    
.loop_f:
    cmp %r10, %r12
    jl .end
    
    # L = qp + 7 * f
    mov %r10, %rax
    imul $56, %rax               # 7 * 8
    mov %r14, %r8
    add %rax, %r8                # r8 = L
    
    # R = qm + 7 * (f + 1)
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    mov %r13, %r9
    add %rax, %r9                # r9 = R
    
    # F = flux + 5 * f
    mov %r10, %rax
    imul $40, %rax               # 5 * 8
    mov %r11, %rcx
    add %rax, %rcx
    mov %rcx, -16(%rbp)          # [rbp-16] = F
    
    # Load densities and pressures
    movsd (%r8), %xmm1           # rL = L[DENS]
    movsd (%r9), %xmm2           # rR = R[DENS]
    movsd 32(%r8), %xmm3         # pL = L[PRES]
    movsd 32(%r9), %xmm4         # pR = R[PRES]
    
    movsd -8(%rbp), %xmm5        # tiny
    
    # Check if (rL < tiny && rL > 0)
    movsd %xmm1, %xmm6
    comisd %xmm5, %xmm6
    jae .check_rR
    movsd const_zero(%rip), %xmm7
    comisd %xmm7, %xmm1
    jbe .check_rR
    jmp .set_zero
    
.check_rR:
    comisd %xmm5, %xmm2
    jae .check_pL
    movsd const_zero(%rip), %xmm7
    comisd %xmm7, %xmm2
    jbe .check_pL
    jmp .set_zero
    
.check_pL:
    comisd %xmm5, %xmm3
    jae .check_pR
    movsd const_zero(%rip), %xmm7
    comisd %xmm7, %xmm3
    jbe .check_pR
    jmp .set_zero
    
.check_pR:
    comisd %xmm5, %xmm4
    jae .compute_c
    movsd const_zero(%rip), %xmm7
    comisd %xmm7, %xmm4
    jbe .compute_c
    
.set_zero:
    mov -16(%rbp), %rax
    movsd const_zero(%rip), %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .next_f
    
.compute_c:
    # Load gamma and compute cL, cR
    movsd 40(%r8), %xmm5         # gammaL = L[GAMC]
    movsd 40(%r9), %xmm6         # gammaR = R[GAMC]
    
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7           # gammaL * pL
    divsd %xmm1, %xmm7           # gammaL * pL / rL
    sqrtsd %xmm7, %xmm5          # cL
    
    movsd %xmm4, %xmm7
    mulsd %xmm6, %xmm7           # gammaR * pR
    divsd %xmm2, %xmm7           # gammaR * pR / rR
    sqrtsd %xmm7, %xmm6          # cR
    
    # Load velocities
    movsd 8(%r8), %xmm7          # uL = L[VELX]
    movsd 8(%r9), %xmm8          # uR = R[VELX]
    
    # Compute SL = min(uL - cL, uR - cR)
    movsd %xmm7, %xmm9
    subsd %xmm5, %xmm9           # uL - cL
    movsd %xmm8, %xmm10
    subsd %xmm6, %xmm10          # uR - cR
    comisd %xmm10, %xmm9
    jbe .SL_is_uLcL
    movsd %xmm10, %xmm9
.SL_is_uLcL:
    movsd %xmm9, -24(%rbp)       # [rbp-24] = SL
    
    # Compute SR = max(uL + cL, uR + cR)
    movsd %xmm7, %xmm9
    addsd %xmm5, %xmm9           # uL + cL
    movsd %xmm8, %xmm10
    addsd %xmm6, %xmm10          # uR + cR
    comisd %xmm10, %xmm9
    jae .SR_is_uLcL
    movsd %xmm10, %xmm9
.SR_is_uLcL:
    movsd %xmm9, -32(%rbp)       # [rbp-32] = SR
    
    # Compute u2L, u2R
    movsd 8(%r8), %xmm9          # L[VELX]
    movsd %xmm9, %xmm10
    mulsd %xmm10, %xmm9
    movsd 16(%r8), %xmm10        # L[VELY]
    movsd %xmm10, %xmm11
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm9
    movsd 24(%r8), %xmm10        # L[VELZ]
    movsd %xmm10, %xmm11
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm9          # u2L
    movsd %xmm9, -40(%rbp)       # [rbp-40] = u2L
    
    movsd 8(%r9), %xmm9          # R[VELX]
    movsd %xmm9, %xmm10
    mulsd %xmm10, %xmm9
    movsd 16(%r9), %xmm10        # R[VELY]
    movsd %xmm10, %xmm11
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm9
    movsd 24(%r9), %xmm10        # R[VELZ]
    movsd %xmm10, %xmm11
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm9          # u2R
    movsd %xmm9, -48(%rbp)       # [rbp-48] = u2R
    
    # Build UL, UR, FL, FR
    # UL[0] = rL
    movsd %xmm1, -56(%rbp)
    # UL[1] = rL * L[VELX]
    movsd 8(%r8), %xmm9
    movsd %xmm1, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, -64(%rbp)
    # UL[2] = rL * L[VELY]
    movsd 16(%r8), %xmm9
    movsd %xmm1, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, -72(%rbp)
    # UL[3] = rL * L[VELZ]
    movsd 24(%r8), %xmm9
    movsd %xmm1, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, -80(%rbp)
    # UL[4] = 0.5 * rL * u2L + L[RHOE]
    movsd -40(%rbp), %xmm9
    movsd %xmm1, %xmm10
    mulsd %xmm10, %xmm9
    movsd const_half(%rip), %xmm10
    mulsd %xmm10, %xmm9
    movsd 48(%r8), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -88(%rbp)
    
    # UR[0] = rR
    movsd %xmm2, -96(%rbp)
    # UR[1] = rR * R[VELX]
    movsd 8(%r9), %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, -104(%rbp)
    # UR[2] = rR * R[VELY]
    movsd 16(%r9), %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, -112(%rbp)
    # UR[3] = rR * R[VELZ]
    movsd 24(%r9), %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, -120(%rbp)
    # UR[4] = 0.5 * rR * u2R + R[RHOE]
    movsd -48(%rbp), %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm10, %xmm9
    movsd const_half(%rip), %xmm10
    mulsd %xmm10, %xmm9
    movsd 48(%r9), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -128(%rbp)
    
    # FL[0] = rL * uL
    movsd 8(%r8), %xmm9
    movsd %xmm1, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, -136(%rbp)      # FL[0]
    # FL[1] = FL[0] * uL + pL
    movsd 8(%r8), %xmm10
    movsd -136(%rbp), %xmm9
    mulsd %xmm10, %xmm9
    addsd %xmm3, %xmm9
    movsd %xmm9, -144(%rbp)
    # FL[2] = FL[0] * L[VELY]
    movsd 16(%r8), %xmm10
    movsd -136(%rbp), %xmm9
    mulsd %xmm10, %xmm9
    movsd %xmm9, -152(%rbp)
    # FL[3] = FL[0] * L[VELZ]
    movsd 24(%r8), %xmm10
    movsd -136(%rbp), %xmm9
    mulsd %xmm10, %xmm9
    movsd %xmm9, -160(%rbp)
    # FL[4] = (UL[4] + pL) * uL
    movsd -88(%rbp), %xmm10
    addsd %xmm3, %xmm10
    movsd 8(%r8), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, -168(%rbp)
    
    # FR[0] = rR * uR
    movsd 8(%r9), %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, -176(%rbp)      # FR[0]
    # FR[1] = FR[0] * uR + pR
    movsd 8(%r9), %xmm10
    movsd -176(%rbp), %xmm9
    mulsd %xmm10, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, -184(%rbp)
    # FR[2] = FR[0] * R[VELY]
    movsd 16(%r9), %xmm10
    movsd -176(%rbp), %xmm9
    mulsd %xmm10, %xmm9
    movsd %xmm9, -192(%rbp)
    # FR[3] = FR[0] * R[VELZ]
    movsd 24(%r9), %xmm10
    movsd -176(%rbp), %xmm9
    mulsd %xmm10, %xmm9
    movsd %xmm9, -200(%rbp)
    # FR[4] = (UR[4] + pR) * uR
    movsd -128(%rbp), %xmm10
    addsd %xmm4, %xmm10
    movsd 8(%r9), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, -208(%rbp)
    
    # Check hybrid
    cmp $0, %rbx
    je .no_hybrid
    
    # Check shock[f] || shock[f+1]
    mov %r10, %rax
    mov (%r15, %rax, 8), %rcx
    mov %r10, %rax
    add $1, %rax
    mov (%r15, %rax, 8), %rdx
    or %rcx, %rdx
    je .no_hybrid
    
    # Hybrid version
    movsd -24(%rbp), %xmm9       # SL
    movsd const_zero(%rip), %xmm10
    comisd %xmm10, %xmm9
    ja .hybrid_SL_positive
    
    movsd -32(%rbp), %xmm9       # SR
    comisd %xmm10, %xmm9
    jl .hybrid_SR_negative
    
    # Hybrid middle case
    movsd -32(%rbp), %xmm9       # SR
    movsd -24(%rbp), %xmm10      # SL
    subsd %xmm10, %xmm9          # SR - SL
    movsd %xmm9, -216(%rbp)      # [rbp-216] = SR - SL
    
    xor %ecx, %ecx
.hybrid_loop:
    cmp $5, %ecx
    jge .next_f
    
    movsd -136(%rbp, %rcx, 8), %xmm9   # FL[v]
    movsd -32(%rbp), %xmm10            # SR
    mulsd %xmm9, %xmm10
    
    movsd -176(%rbp, %rcx, 8), %xmm9   # FR[v]
    movsd -24(%rbp), %xmm11            # SL
    mulsd %xmm9, %xmm11
    
    subsd %xmm11, %xmm10               # SR * FL[v] - SL * FR[v]
    
    movsd -32(%rbp), %xmm11            # SR
    movsd -24(%rbp), %xmm12            # SL
    mulsd %xmm12, %xmm11               # SR * SL
    
    movsd -96(%rbp, %rcx, 8), %xmm12   # UR[v]
    movsd -56(%rbp, %rcx, 8), %xmm13   # UL[v]
    subsd %xmm13, %xmm12               # UR[v] - UL[v]
    
    mulsd %xmm12, %xmm11               # SR * SL * (UR[v] - UL[v])
    addsd %xmm11, %xmm10
    
    movsd -216(%rbp), %xmm11           # SR - SL
    divsd %xmm11, %xmm10
    
    mov -16(%rbp), %rax
    movsd %xmm10, (%rax, %rcx, 8)
    
    add $1, %ecx
    jmp .hybrid_loop
    
.hybrid_SL_positive:
    xor %ecx, %ecx
.hybrid_FL_loop:
    cmp $5, %ecx
    jge .next_f
    movsd -136(%rbp, %rcx, 8), %xmm9
    mov -16(%rbp), %rax
    movsd %xmm9, (%rax, %rcx, 8)
    add $1, %ecx
    jmp .hybrid_FL_loop
    
.hybrid_SR_negative:
    xor %ecx, %ecx
.hybrid_FR_loop:
    cmp $5, %ecx
    jge .next_f
    movsd -176(%rbp, %rcx, 8), %xmm9
    mov -16(%rbp), %rax
    movsd %xmm9, (%rax, %rcx, 8)
    add $1, %ecx
    jmp .hybrid_FR_loop
    
.no_hybrid:
    movsd -24(%rbp), %xmm9       # SL
    movsd const_zero(%rip), %xmm10
    comisd %xmm10, %xmm9
    jae .SL_nonneg
    
    # Compute qs
    movsd 8(%r9), %xmm9          # uR = R[VELX]
    movsd -32(%rbp), %xmm10      # SR
    subsd %xmm9, %xmm10          # SR - uR
    movsd %xmm2, %xmm11          # rR
    mulsd %xmm10, %xmm11         # rR * (SR - uR)
    
    movsd 8(%r8), %xmm9          # uL = L[VELX]
    movsd -24(%rbp), %xmm10      # SL
    subsd %xmm9, %xmm10          # SL - uL
    movsd %xmm1, %xmm12          # rL
    mulsd %xmm10, %xmm12         # rL * (SL - uL)
    
    subsd %xmm12, %xmm11         # rR * (SR - uR) - rL * (SL - uL)
    
    movsd %xmm3, %xmm12
    subsd %xmm4, %xmm12          # pL - pR
    addsd %xmm12, %xmm11          # rR * (SR - uR) - rL * (SL - uL) + pL - pR
    
    movsd 8(%r9), %xmm9          # uR = R[VELX]
    movsd -32(%rbp), %xmm10      # SR
    subsd %xmm9, %xmm10          # SR - uR
    movsd %xmm2, %xmm12          # rR
    mulsd %xmm10, %xmm12         # rR * (SR - uR)
    
    movsd 8(%r8), %xmm9          # uL = L[VELX]
    movsd -24(%rbp), %xmm10      # SL
    subsd %xmm9, %xmm10          # SL - uL
    movsd %xmm1, %xmm13          # rL
    mulsd %xmm10, %xmm13         # rL * (SL - uL)
    
    subsd %xmm13, %xmm12         # rR * (SR - uR) - rL * (SL - uL)
    
    divsd %xmm12, %xmm11         # qs
    movsd %xmm11, -216(%rbp)     # [rbp-216] = qs
    
    # Compute nL, dL, nR, dR, ps
    movsd -24(%rbp), %xmm9       # SL
    movsd 8(%r8), %xmm10         # uL
    subsd %xmm10, %xmm9          # SL - uL = nL
    movsd %xmm9, -224(%rbp)      # [rbp-224] = nL
    
    movsd -24(%rbp), %xmm9       # SL
    movsd -216(%rbp), %xmm10     # qs
    subsd %xmm10, %xmm9          # SL - qs = dL
    movsd %xmm9, -232(%rbp)      # [rbp-232] = dL
    
    movsd -32(%rbp), %xmm9       # SR
    movsd 8(%r9), %xmm10         # uR
    subsd %xmm10, %xmm9          # SR - uR = nR
    movsd %xmm9, -240(%rbp)      # [rbp-240] = nR
    
    movsd -32(%rbp), %xmm9       # SR
    movsd -216(%rbp), %xmm10     # qs
    subsd %xmm10, %xmm9          # SR - qs = dR
    movsd %xmm9, -248(%rbp)      # [rbp-248] = dR
    
    # ps = rL * nL * (qs - uL) + pL
    movsd %xmm1, %xmm9           # rL
    movsd -224(%rbp), %xmm10     # nL
    mulsd %xmm10, %xmm9
    movsd -216(%rbp), %xmm10     # qs
    movsd 8(%r8), %xmm11         # uL
    subsd %xmm11, %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm3, %xmm9           # + pL
    movsd %xmm9, -256(%rbp)      # [rbp-256] = ps
    
    # Check if qs >= 0
    movsd -216(%rbp), %xmm9      # qs
    movsd const_zero(%rip), %xmm10
    comisd %xmm10, %xmm9
    jae .qs_nonneg
    
    # Check if SR >= 0
    movsd -32(%rbp), %xmm9       # SR
    comisd %xmm10, %xmm9
    jl .SR_neg
    
    # SR >= 0, so use R state
    movsd -32(%rbp), %xmm9       # SR = S
    movsd %xmm9, -224(%rbp)      # reuse [rbp-224] as S
    
    # US computation for R
    movsd %xmm2, %xmm9           # UR[0] = rR
    movsd -240(%rbp), %xmm10     # nR
    mulsd %xmm10, %xmm9
    movsd -248(%rbp), %xmm10     # dR
    divsd %xmm10, %xmm9
    movsd %xmm9, -232(%rbp)      # US[0]
    
    movsd -232(%rbp), %xmm9
    movsd -216(%rbp), %xmm10     # qs
    mulsd %xmm10, %xmm9
    movsd %xmm9, -240(%rbp)      # US[1]
    
    movsd -112(%rbp), %xmm9      # UR[2]
    movsd -240(%rbp), %xmm10     # nR
    mulsd %xmm10, %xmm9
    movsd -248(%rbp), %xmm10     # dR
    divsd %xmm10, %xmm9
    movsd %xmm9, -248(%rbp)      # US[2]
    
    movsd -120(%rbp), %xmm9      # UR[3]
    movsd -240(%rbp), %xmm10     # nR
    mulsd %xmm10, %xmm9
    movsd -248(%rbp), %xmm10     # dR
    divsd %xmm10, %xmm9
    movsd %xmm9, -256(%rbp)      # US[3]
    
    movsd -128(%rbp), %xmm9      # UR[4]
    movsd -240(%rbp), %xmm10     # nR
    mulsd %xmm10, %xmm9
    movsd -248(%rbp), %xmm10     # dR
    divsd %xmm10, %xmm9
    
    movsd -256(%rbp), %xmm10     # ps
    movsd -216(%rbp), %xmm11     # qs
    mulsd %xmm11, %xmm10         # ps * qs
    
    movsd %xmm4, %xmm11          # pR
    movsd 8(%r9), %xmm12         # uR
    mulsd %xmm12, %xmm11
    subsd %xmm11, %xmm10         # ps * qs - pR * uR
    
    movsd -248(%rbp), %xmm11     # dR
    divsd %xmm11, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -200(%rbp)      # US[4], reuse FR[4]
    
    # Compute F = FR + S * (US - U)
    xor %ecx, %ecx
.compute_flux_R:
    cmp $5, %ecx
    jge .next_f
    
    movsd -176(%rbp, %rcx, 8), %xmm9   # FR[v]
    
    cmp $0, %ecx
    je .comp_R0
    cmp $1, %ecx
    je .comp_R1
    jmp .comp_R_rest
    
.comp_R0:
    movsd -232(%rbp), %xmm10
    jmp .comp_R_sub
.comp_R1:
    movsd -240(%rbp), %xmm10
    jmp .comp_R_sub
.comp_R_rest:
    movsd -232(%rbp, %rcx, 8), %xmm10
    
.comp_R_sub:
    movsd -96(%rbp, %rcx, 8), %xmm11   # UR[v]
    subsd %xmm11, %xmm10               # US[v] - U[v]
    
    movsd -224(%rbp), %xmm11           # S
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm9
    
    mov -16(%rbp), %rax
    movsd %xmm9, (%rax, %rcx, 8)
    
    add $1, %ecx
    jmp .compute_flux_R
    
.SR_neg:
    # SR < 0, use FR
    xor %ecx, %ecx
.copy_FR:
    cmp $5, %ecx
    jge .next_f
    movsd -176(%rbp, %rcx, 8), %xmm9
    mov -16(%rbp), %rax
    movsd %xmm9, (%rax, %rcx, 8)
    add $1, %ecx
    jmp .copy_FR
    
.qs_nonneg:
    # Use L state
    movsd -24(%rbp), %xmm9       # SL = S
    movsd %xmm9, -224(%rbp)
    
    # US computation for L
    movsd %xmm1, %xmm9           # UL[0] = rL
    movsd -224(%rbp), %xmm10     # nL
    mulsd %xmm10, %xmm9
    movsd -232(%rbp), %xmm10     # dL
    divsd %xmm10, %xmm9
    movsd %xmm9, -232(%rbp)      # US[0]
    
    movsd -232(%rbp), %xmm9
    movsd -216(%rbp), %xmm10     # qs
    mulsd %xmm10, %xmm9
    movsd %xmm9, -240(%rbp)      # US[1]
    
    movsd -72(%rbp), %xmm9       # UL[2]
    movsd -224(%rbp), %xmm10     # nL
    mulsd %xmm10, %xmm9
    movsd -232(%rbp), %xmm10     # dL
    divsd %xmm10, %xmm9
    movsd %xmm9, -248(%rbp)      # US[2]
    
    movsd -80(%rbp), %xmm9       # UL[3]
    movsd -224(%rbp), %xmm10     # nL
    mulsd %xmm10, %xmm9
    movsd -232(%rbp), %xmm10     # dL
    divsd %xmm10, %xmm9
    movsd %xmm9, -256(%rbp)      # US[3]
    
    movsd -88(%rbp), %xmm9       # UL[4]
    movsd -224(%rbp), %xmm10     # nL
    mulsd %xmm10, %xmm9
    movsd -232(%rbp), %xmm10     # dL
    divsd %xmm10, %xmm9
    
    movsd -256(%rbp), %xmm10     # ps
    movsd -216(%rbp), %xmm11     # qs
    mulsd %xmm11, %xmm10         # ps * qs
    
    movsd %xmm3, %xmm11          # pL
    movsd 8(%r8), %xmm12         # uL
    mulsd %xmm12, %xmm11
    subsd %xmm11, %xmm10         # ps * qs - pL * uL
    
    movsd -232(%rbp), %xmm11     # dL
    divsd %xmm11, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -168(%rbp)      # US[4], reuse FL[4]
    
    # Compute F = FL + S * (US - U)
    xor %ecx, %ecx
.compute_flux_L:
    cmp $5, %ecx
    jge .next_f
    
    movsd -136(%rbp, %rcx, 8), %xmm9   # FL[v]
    
    cmp $0, %ecx
    je .comp_L0
    cmp $1, %ecx
    je .comp_L1
    jmp .comp_L_rest
    
.comp_L0:
    movsd -232(%rbp), %xmm10
    jmp .comp_L_sub
.comp_L1:
    movsd -240(%rbp), %xmm10
    jmp .comp_L_sub
.comp_L_rest:
    movsd -232(%rbp, %rcx, 8), %xmm10
    
.comp_L_sub:
    movsd -56(%rbp, %rcx, 8), %xmm11   # UL[v]
    subsd %xmm11, %xmm10               # US[v] - U[v]
    
    movsd -224(%rbp), %xmm11           # S
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm9
    
    mov -16(%rbp), %rax
    movsd %xmm9, (%rax, %rcx, 8)
    
    add $1, %ecx
    jmp .compute_flux_L
    
.SL_nonneg:
    xor %ecx, %ecx
.copy_FL:
    cmp $5, %ecx
    jge .next_f
    movsd -136(%rbp, %rcx, 8), %xmm9
    mov -16(%rbp), %rax
    movsd %xmm9, (%rax, %rcx, 8)
    add $1, %ecx
    jmp .copy_FL
    
.next_f:
    add $1, %r10
    jmp .loop_f
    
.end:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
