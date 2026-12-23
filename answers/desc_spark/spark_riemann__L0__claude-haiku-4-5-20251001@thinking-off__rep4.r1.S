.globl spark_riemann
.text

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers (and allocate space for locals)
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate stack space for local arrays:
    # UL[5] at rsp-40, UR[5] at rsp-80, FL[5] at rsp-120, FR[5] at rsp-160, US[5] at rsp-200
    # SL and SR at rsp-208 and rsp-216
    sub $224, %rsp
    
    # Save arguments
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = qm
    mov %rdx, %r14            # r14 = qp
    mov %rcx, %r15            # r15 = shock
    mov %r8, %rbx             # rbx = hybrid
    movsd %xmm0, -232(%rbp)   # save tiny
    
    # Get flux pointer (7th argument on stack)
    mov 16(%rbp), %r11        # r11 = flux
    
    xor %r10d, %r10d          # r10d = f = 0
    
.L_face_loop:
    cmp %r10d, %r12d
    jle .L_loop_done
    
    # L = qp + 7 * f
    mov %r10, %rax
    imul $56, %rax            # 7 * 8 = 56
    lea (%r14, %rax), %r8     # r8 = L
    
    # R = qm + 7 * (f + 1)
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    lea (%r13, %rax), %r9     # r9 = R
    
    # F = flux + 5 * f
    mov %r10, %rax
    imul $40, %rax            # 5 * 8 = 40
    lea (%r11, %rax), %rcx    # rcx = F
    
    # Load states
    movsd (%r8), %xmm1        # rL
    movsd 8(%r8), %xmm2       # uL
    movsd 32(%r8), %xmm3      # pL
    
    movsd (%r9), %xmm4        # rR
    movsd 8(%r9), %xmm5       # uR
    movsd 32(%r9), %xmm6      # pR
    
    movsd -232(%rbp), %xmm7   # tiny
    
    # Check tiny condition
    xorpd %xmm0, %xmm0
    
    # Check rL
    comisd %xmm7, %xmm1
    jb .L_check_rL_pos
    jmp .L_check_rR_tiny
.L_check_rL_pos:
    comisd %xmm0, %xmm1
    ja .L_zero_flux
    
.L_check_rR_tiny:
    comisd %xmm7, %xmm4
    jb .L_check_rR_pos
    jmp .L_check_pL_tiny
.L_check_rR_pos:
    comisd %xmm0, %xmm4
    ja .L_zero_flux
    
.L_check_pL_tiny:
    comisd %xmm7, %xmm3
    jb .L_check_pL_pos
    jmp .L_check_pR_tiny
.L_check_pL_pos:
    comisd %xmm0, %xmm3
    ja .L_zero_flux
    
.L_check_pR_tiny:
    comisd %xmm7, %xmm6
    jb .L_check_pR_pos
    jmp .L_compute_speeds
.L_check_pR_pos:
    comisd %xmm0, %xmm6
    ja .L_zero_flux
    
.L_zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx)
    movsd %xmm0, 8(%rcx)
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    jmp .L_next_face
    
.L_compute_speeds:
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd 40(%r8), %xmm10
    movapd %xmm3, %xmm11
    mulsd %xmm10, %xmm11
    divsd %xmm1, %xmm11
    sqrtsd %xmm11, %xmm11     # xmm11 = cL
    
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd 40(%r9), %xmm12
    movapd %xmm6, %xmm13
    mulsd %xmm12, %xmm13
    divsd %xmm4, %xmm13
    sqrtsd %xmm13, %xmm13     # xmm13 = cR
    
    # SL = min(uL - cL, uR - cR)
    movapd %xmm2, %xmm14
    subsd %xmm11, %xmm14      # uL - cL
    movapd %xmm5, %xmm15
    subsd %xmm13, %xmm15      # uR - cR
    comisd %xmm15, %xmm14
    jbe .L_SL_first
    movapd %xmm15, %xmm14
.L_SL_first:
    movsd %xmm14, -208(%rbp)  # save SL
    
    # SR = max(uL + cL, uR + cR)
    movapd %xmm2, %xmm14
    addsd %xmm11, %xmm14      # uL + cL
    movapd %xmm5, %xmm15
    addsd %xmm13, %xmm15      # uR + cR
    comisd %xmm15, %xmm14
    jae .L_SR_first
    movapd %xmm15, %xmm14
.L_SR_first:
    movsd %xmm14, -216(%rbp)  # save SR
    
    # Compute u2L and u2R
    movsd 8(%r8), %xmm14
    movapd %xmm14, %xmm15
    mulsd %xmm15, %xmm15
    movsd 16(%r8), %xmm0
    movapd %xmm0, %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm15
    movsd 24(%r8), %xmm0
    movapd %xmm0, %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm15      # xmm15 = u2L
    
    movsd 8(%r9), %xmm14
    movapd %xmm14, %xmm13
    mulsd %xmm13, %xmm13
    movsd 16(%r9), %xmm0
    movapd %xmm0, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm13
    movsd 24(%r9), %xmm0
    movapd %xmm0, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm13      # xmm13 = u2R
    
    # Build UL
    movsd (%r8), %xmm14       # rL
    movsd %xmm14, -40(%rbp)   # UL[0] = rL
    
    movapd %xmm14, %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, -32(%rbp)    # UL[1] = rL * uL
    
    movapd %xmm14, %xmm0
    mulsd 16(%r8), %xmm0
    movsd %xmm0, -24(%rbp)    # UL[2] = rL * vL
    
    movapd %xmm14, %xmm0
    mulsd 24(%r8), %xmm0
    movsd %xmm0, -16(%rbp)    # UL[3] = rL * wL
    
    movapd %xmm14, %xmm0
    mulsd %xmm15, %xmm0       # rL * u2L
    movsd %xmm0, -8(%rbp)
    mulsd .LC0(%rip), %xmm0   # 0.5 * rL * u2L
    addsd 48(%r8), %xmm0      # + L[RHOE]
    movsd %xmm0, -8(%rbp)     # UL[4]
    
    # Build UR
    movsd (%r9), %xmm14       # rR
    movsd %xmm14, -80(%rbp)   # UR[0] = rR
    
    movapd %xmm14, %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, -72(%rbp)    # UR[1] = rR * uR
    
    movapd %xmm14, %xmm0
    mulsd 16(%r9), %xmm0
    movsd %xmm0, -64(%rbp)    # UR[2] = rR * vR
    
    movapd %xmm14, %xmm0
    mulsd 24(%r9), %xmm0
    movsd %xmm0, -56(%rbp)    # UR[3] = rR * wR
    
    movapd %xmm14, %xmm0
    mulsd %xmm13, %xmm0       # rR * u2R
    mulsd .LC0(%rip), %xmm0   # 0.5 * rR * u2R
    addsd 48(%r9), %xmm0      # + R[RHOE]
    movsd %xmm0, -48(%rbp)    # UR[4]
    
    # Build FL
    movsd (%r8), %xmm14       # rL
    movsd 8(%r8), %xmm0       # uL
    movapd %xmm14, %xmm10
    mulsd %xmm0, %xmm10       # rL * uL
    movsd %xmm10, -120(%rbp)  # FL[0]
    
    movapd %xmm10, %xmm11
    mulsd %xmm0, %xmm11       # FL[0] * uL
    addsd 32(%r8), %xmm11     # + pL
    movsd %xmm11, -112(%rbp)  # FL[1]
    
    movapd %xmm10, %xmm11
    mulsd 16(%r8), %xmm11
    movsd %xmm11, -104(%rbp)  # FL[2]
    
    movapd %xmm10, %xmm11
    mulsd 24(%r8), %xmm11
    movsd %xmm11, -96(%rbp)   # FL[3]
    
    movsd -8(%rbp), %xmm11    # UL[4]
    addsd 32(%r8), %xmm11     # + pL
    mulsd %xmm0, %xmm11       # * uL
    movsd %xmm11, -88(%rbp)   # FL[4]
    
    # Build FR
    movsd (%r9), %xmm14       # rR
    movsd 8(%r9), %xmm0       # uR
    movapd %xmm14, %xmm10
    mulsd %xmm0, %xmm10       # rR * uR
    movsd %xmm10, -160(%rbp)  # FR[0]
    
    movapd %xmm10, %xmm11
    mulsd %xmm0, %xmm11       # FR[0] * uR
    addsd 32(%r9), %xmm11     # + pR
    movsd %xmm11, -152(%rbp)  # FR[1]
    
    movapd %xmm10, %xmm11
    mulsd 16(%r9), %xmm11
    movsd %xmm11, -144(%rbp)  # FR[2]
    
    movapd %xmm10, %xmm11
    mulsd 24(%r9), %xmm11
    movsd %xmm11, -136(%rbp)  # FR[3]
    
    movsd -48(%rbp), %xmm11   # UR[4]
    addsd 32(%r9), %xmm11     # + pR
    mulsd %xmm0, %xmm11       # * uR
    movsd %xmm11, -128(%rbp)  # FR[4]
    
    # Check hybrid shock
    test %rbx, %rbx
    jz .L_no_hybrid_check
    
    mov (%r15, %r10, 8), %rax
    test %rax, %rax
    jnz .L_is_shock
    
    mov %r10, %rax
    add $1, %rax
    mov (%r15, %rax, 8), %rax
    test %rax, %rax
    jz .L_no_shock
    
.L_is_shock:
    movsd -208(%rbp), %xmm0   # SL
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm0
    jg .L_SL_pos
    
    movsd -216(%rbp), %xmm0   # SR
    comisd %xmm14, %xmm0
    jl .L_SR_neg
    
    # Mixed case
    movsd -208(%rbp), %xmm0   # SL
    movsd -216(%rbp), %xmm1   # SR
    
    movsd -120(%rbp), %xmm2   # FL[0]
    movsd -160(%rbp), %xmm3   # FR[0]
    
    movapd %xmm1, %xmm4
    mulsd %xmm2, %xmm4        # SR * FL[0]
    movapd %xmm0, %xmm5
    mulsd %xmm3, %xmm5        # SL * FR[0]
    subsd %xmm5, %xmm4        # SR*FL[0] - SL*FR[0]
    
    movapd %xmm1, %xmm5
    mulsd %xmm0, %xmm5        # SR * SL
    movsd -40(%rbp), %xmm6    # UR[0]
    movsd -40(%rbp), %xmm7    # UL[0]
    subsd %xmm7, %xmm6        # UR[0] - UL[0]
    mulsd %xmm5, %xmm6        # SR*SL*(UR[0]-UL[0])
    addsd %xmm6, %xmm4        # numerator
    
    subsd %xmm0, %xmm1        # SR - SL
    divsd %xmm1, %xmm4
    movsd %xmm4, (%rcx)
    
    # Do this for all 5 components
    mov $1, %eax
.L_hybrid_loop:
    cmp $5, %eax
    jge .L_next_face
    
    lea -120(%rbp), %rdx      # FL
    lea -160(%rbp), %r8       # FR
    lea -40(%rbp), %r9        # UL
    lea -80(%rbp), %rbx       # UR
    
    mov %rax, %rdi
    imul $8, %rdi
    
    movsd -208(%rbp), %xmm0   # SL
    movsd -216(%rbp), %xmm1   # SR
    
    movsd (%rdx, %rdi), %xmm2 # FL[i]
    movsd (%r8, %rdi), %xmm3  # FR[i]
    
    movapd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    movapd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    
    movapd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd (%rbx, %rdi), %xmm6
    movsd (%r9, %rdi), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    movapd %xmm1, %xmm5
    subsd %xmm0, %xmm5
    divsd %xmm5, %xmm4
    movsd %xmm4, (%rcx, %rdi)
    
    inc %eax
    jmp .L_hybrid_loop
    
.L_SL_pos:
    movsd -120(%rbp), %xmm0
    movsd %xmm0, (%rcx)
    movsd -112(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd -104(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd -96(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd -88(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    jmp .L_next_face
    
.L_SR_neg:
    movsd -160(%rbp), %xmm0
    movsd %xmm0, (%rcx)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    jmp .L_next_face
    
.L_no_shock:
.L_no_hybrid_check:
    # Standard Riemann solver
    movsd -208(%rbp), %xmm0   # SL
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm0
    jge .L_SL_nonneg
    
    # SL < 0: compute qs and handle star region
    movsd (%r8), %xmm1        # rL
    movsd 8(%r8), %xmm2       # uL
    movsd (%r9), %xmm3        # rR
    movsd 8(%r9), %xmm4       # uR
    movsd 32(%r8), %xmm5      # pL
    movsd 32(%r9), %xmm6      # pR
    
    movsd -208(%rbp), %xmm7   # SL
    movsd -216(%rbp), %xmm8   # SR
    
    # qs = (rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR) / (rR * (SR - uR) - rL * (SL - uL))
    
    movapd %xmm8, %xmm9
    subsd %xmm4, %xmm9        # SR - uR
    movapd %xmm3, %xmm10
    mulsd %xmm4, %xmm10       # rR * uR
    mulsd %xmm9, %xmm10       # rR * uR * (SR - uR)
    
    movapd %xmm7, %xmm11
    subsd %xmm2, %xmm11       # SL - uL
    movapd %xmm1, %xmm12
    mulsd %xmm2, %xmm12       # rL * uL
    mulsd %xmm11, %xmm12      # rL * uL * (SL - uL)
    
    subsd %xmm12, %xmm10      # rR*uR*(SR-uR) - rL*uL*(SL-uL)
    subsd %xmm6, %xmm5        # pL - pR
    addsd %xmm5, %xmm10       # numerator of qs
    
    movapd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    movapd %xmm8, %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm12, %xmm9
    
    movapd %xmm1, %xmm12
    mulsd %xmm11, %xmm12
    subsd %xmm12, %xmm9
    
    divsd %xmm9, %xmm10       # qs
    
    # ps = rL * (SL - uL) * (qs - uL) + pL
    movapd %xmm1, %xmm11
    movapd %xmm7, %xmm12
    subsd %xmm2, %xmm12
    mulsd %xmm12, %xmm11
    movapd %xmm10, %xmm12
    subsd %xmm2, %xmm12
    mulsd %xmm12, %xmm11
    addsd 32(%r8), %xmm11     # ps
    
    # Check qs and SR
    comisd %xmm14, %xmm10     # qs vs 0
    jl .L_qs_neg
    
    comisd %xmm14, %xmm8      # SR vs 0
    jl .L_both_invalid
    
    # qs >= 0 and SR >= 0: use left star state
    movsd -208(%rbp), %xmm12  # SL
    
    movsd -40(%rbp), %xmm0    # UL[0]
    movapd %xmm12, %xmm1
    subsd 8(%r8), %xmm1       # SL - uL (nL)
    movapd %xmm12, %xmm2
    subsd %xmm10, %xmm2       # SL - qs (dL)
    divsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1        # US[0]
    
    movsd %xmm1, -200(%rbp)   # US[0]
    
    movapd %xmm1, %xmm3
    mulsd %xmm10, %xmm3       # US[1]
    movsd %xmm3, -192(%rbp)   # US[1]
    
    movsd -32(%rbp), %xmm0    # UL[2]
    movapd %xmm12, %xmm3
    subsd 8(%r8), %xmm3       # SL - uL (nL)
    movapd %xmm12, %xmm4
    subsd %xmm10, %xmm4       # SL - qs (dL)
    divsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3        # UL[2] * nL / dL
    movsd %xmm3, -184(%rbp)   # US[2]
    
    movsd -24(%rbp), %xmm0    # UL[3]
    movapd %xmm12, %xmm3
    subsd 8(%r8), %xmm3
    movapd %xmm12, %xmm4
    subsd %xmm10, %xmm4
    divsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -176(%rbp)   # US[3]
    
    movsd -8(%rbp), %xmm0     # UL[4]
    movapd %xmm12, %xmm3
    subsd 8(%r8), %xmm3
    movapd %xmm12, %xmm4
    subsd %xmm10, %xmm4
    divsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    
    movapd %xmm11, %xmm0
    mulsd %xmm10, %xmm0       # ps * qs
    movsd 32(%r8), %xmm1      # pL
    movsd 8(%r8), %xmm2       # uL
    mulsd %xmm2, %xmm1        # pL * uL
    subsd %xmm1, %xmm0        # ps * qs - pL * uL
    movapd %xmm12, %xmm1
    subsd 8(%r8), %xmm1
    movapd %xmm12, %xmm2
    subsd %xmm10, %xmm2
    divsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    addsd %xmm0, %xmm3        # US[4]
    movsd %xmm3, -168(%rbp)   # US[4]
    
    movsd -120(%rbp), %xmm0   # FL[0]
    movsd -112(%rbp), %xmm1   # FL[1]
    movsd -104(%rbp), %xmm2   # FL[2]
    movsd -96(%rbp), %xmm3    # FL[3]
    movsd -88(%rbp), %xmm4    # FL[4]
    
    movsd -208(%rbp), %xmm5   # SL
    movsd -40(%rbp), %xmm6    # UL[0]
    movsd -200(%rbp), %xmm7   # US[0]
    
    subsd %xmm6, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rcx)
    
    mov $1, %eax
.L_flux_star_loop:
    cmp $5, %eax
    jge .L_next_face
    
    lea -120(%rbp), %rdx      # FL
    lea -40(%rbp), %r8        # UL
    lea -200(%rbp), %r9       # US
    
    mov %rax, %rdi
    imul $8, %rdi
    
    movsd (%rdx, %rdi), %xmm0
    movsd -208(%rbp), %xmm1   # SL
    movsd (%r9, %rdi), %xmm2
    movsd (%r8, %rdi), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rcx, %rdi)
    
    inc %eax
    jmp .L_flux_star_loop
    
.L_qs_neg:
    comisd %xmm14, %xmm8      # SR vs 0
    jl .L_both_invalid
    
    # qs < 0 and SR >= 0: use right star state
    movsd -216(%rbp), %xmm12  # SR
    
    movsd -80(%rbp), %xmm0    # UR[0]
    movapd %xmm12, %xmm1
    subsd 8(%r9), %xmm1       # SR - uR (nR)
    movapd %xmm12, %xmm2
    subsd %xmm10, %xmm2       # SR - qs (dR)
    divsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1        # US[0]
    movsd %xmm1, -200(%rbp)
    
    movsd %xmm1, -192(%rbp)
    mulsd %xmm10, %xmm1
    movsd %xmm1, -192(%rbp)   # US[1]
    
    movsd -72(%rbp), %xmm0    # UR[2]
    movapd %xmm12, %xmm3
    subsd 8(%r9), %xmm3
    movapd %xmm12, %xmm4
    subsd %xmm10, %xmm4
    divsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -184(%rbp)   # US[2]
    
    movsd -64(%rbp), %xmm0    # UR[3]
    movapd %xmm12, %xmm3
    subsd 8(%r9), %xmm3
    movapd %xmm12, %xmm4
    subsd %xmm10, %xmm4
    divsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -176(%rbp)   # US[3]
    
    movsd -48(%rbp), %xmm0    # UR[4]
    movapd %xmm12, %xmm3
    subsd 8(%r9), %xmm3
    movapd %xmm12, %xmm4
    subsd %xmm10, %xmm4
    divsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    
    movapd %xmm11, %xmm0
    mulsd %xmm10, %xmm0
    movsd 32(%r9), %xmm1      # pR
    movsd 8(%r9), %xmm2       # uR
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movapd %xmm12, %xmm1
    subsd 8(%r9), %xmm1
    movapd %xmm12, %xmm2
    subsd %xmm10, %xmm2
    divsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    addsd %xmm0, %xmm3
    movsd %xmm3, -168(%rbp)   # US[4]
    
    movsd -160(%rbp), %xmm0   # FR[0]
    movsd -152(%rbp), %xmm1   # FR[1]
    movsd -144(%rbp), %xmm2   # FR[2]
    movsd -136(%rbp), %xmm3   # FR[3]
    movsd -128(%rbp), %xmm4   # FR[4]
    
    movsd -216(%rbp), %xmm5   # SR
    movsd -80(%rbp), %xmm6    # UR[0]
    movsd -200(%rbp), %xmm7   # US[0]
    
    subsd %xmm6, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rcx)
    
    mov $1, %eax
.L_flux_star_loop2:
    cmp $5, %eax
    jge .L_next_face
    
    lea -160(%rbp), %rdx      # FR
    lea -80(%rbp), %r8        # UR
    lea -200(%rbp), %r9       # US
    
    mov %rax, %rdi
    imul $8, %rdi
    
    movsd (%rdx, %rdi), %xmm0
    movsd -216(%rbp), %xmm1   # SR
    movsd (%r9, %rdi), %xmm2
    movsd (%r8, %rdi), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rcx, %rdi)
    
    inc %eax
    jmp .L_flux_star_loop2
    
.L_both_invalid:
    movsd -160(%rbp), %xmm0
    movsd %xmm0, (%rcx)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    jmp .L_next_face
    
.L_SL_nonneg:
    movsd -120(%rbp), %xmm0
    movsd %xmm0, (%rcx)
    movsd -112(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd -104(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd -96(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd -88(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    
.L_next_face:
    inc %r10
    jmp .L_face_loop
    
.L_loop_done:
    add $224, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.5
