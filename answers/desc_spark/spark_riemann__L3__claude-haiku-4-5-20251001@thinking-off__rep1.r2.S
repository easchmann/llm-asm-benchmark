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
    sub $240, %rsp
    # After pushes: rsp is 16-byte aligned at function entry
    # We have 6 push instructions (48 bytes) + sub 240 = 288, so rsp%16 = 0
    
    # Arguments (System V calling convention):
    # rdi: n, rsi: qm, rdx: qp, rcx: shock, r8: hybrid, xmm0: tiny, r9: flux
    
    mov %rdi, %r14
    mov %rsi, %r12
    mov %rdx, %r13
    mov %rcx, %rbx
    mov %r8, %r15
    movsd %xmm0, -8(%rbp)
    mov %r9, %r11
    xor %r10, %r10          # face counter
    
.face_loop:
    cmp %r14, %r10
    jge .done
    
    # Load left state (qp, cell f-1, at right face)
    mov %r10, %rax
    shl $3, %rax            # multiply by 8
    lea 0(%r13,%rax,7), %rax # qp + 7*8*f
    
    movsd 0(%rax), %xmm1    # rhoL
    movsd 8(%rax), %xmm2    # uL
    movsd 16(%rax), %xmm3   # vL
    movsd 24(%rax), %xmm4   # wL
    movsd 32(%rax), %xmm5   # pL
    movsd 40(%rax), %xmm6   # gammaL
    movsd 48(%rax), %xmm7   # eL (internal energy per volume)
    
    # Load right state (qm, cell f, at left face)
    mov %r10, %rax
    add $1, %rax
    shl $3, %rax
    lea 0(%r12,%rax,7), %rax # qm + 7*8*(f+1)
    
    movsd 0(%rax), %xmm8    # rhoR
    movsd 8(%rax), %xmm9    # uR
    movsd 16(%rax), %xmm10  # vR
    movsd 24(%rax), %xmm11  # wR
    movsd 32(%rax), %xmm12  # pR
    movsd 40(%rax), %xmm13  # gammaR
    movsd 48(%rax), %xmm14  # eR
    
    # Store to stack
    movsd %xmm1, -16(%rbp)  # rhoL
    movsd %xmm2, -24(%rbp)  # uL
    movsd %xmm3, -32(%rbp)  # vL
    movsd %xmm4, -40(%rbp)  # wL
    movsd %xmm5, -48(%rbp)  # pL
    movsd %xmm6, -56(%rbp)  # gammaL
    movsd %xmm7, -64(%rbp)  # eL
    movsd %xmm8, -72(%rbp)  # rhoR
    movsd %xmm9, -80(%rbp)  # uR
    movsd %xmm10, -88(%rbp) # vR
    movsd %xmm11, -96(%rbp) # wR
    movsd %xmm12, -104(%rbp) # pR
    movsd %xmm13, -112(%rbp) # gammaR
    movsd %xmm14, -120(%rbp) # eR
    
    # Check densities and pressures against tiny
    movsd -8(%rbp), %xmm0   # tiny
    xorpd %xmm15, %xmm15    # zero
    
    # Check rhoL > tiny and rhoL > 0
    comisd %xmm0, %xmm1
    jbe .zero_flux
    comisd %xmm15, %xmm1
    jbe .zero_flux
    
    # Check rhoR > tiny and rhoR > 0
    comisd %xmm0, %xmm8
    jbe .zero_flux
    comisd %xmm15, %xmm8
    jbe .zero_flux
    
    # Check pL > tiny and pL > 0
    comisd %xmm0, %xmm5
    jbe .zero_flux
    comisd %xmm15, %xmm5
    jbe .zero_flux
    
    # Check pR > tiny and pR > 0
    comisd %xmm0, %xmm12
    jbe .zero_flux
    comisd %xmm15, %xmm12
    jbe .zero_flux
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd -56(%rbp), %xmm0  # gammaL
    mulsd -48(%rbp), %xmm0  # gamma * pL
    divsd -16(%rbp), %xmm0  # / rhoL
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -128(%rbp) # cL
    
    movsd -112(%rbp), %xmm0 # gammaR
    mulsd -104(%rbp), %xmm0
    divsd -72(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -136(%rbp) # cR
    
    # Compute total energies: E = 0.5 * rho * (u^2 + v^2 + w^2) + e
    # EL
    movsd -24(%rbp), %xmm0  # uL
    mulsd %xmm0, %xmm0      # uL^2
    movsd -32(%rbp), %xmm1  # vL
    mulsd %xmm1, %xmm1      # vL^2
    addsd %xmm1, %xmm0
    movsd -40(%rbp), %xmm1  # wL
    mulsd %xmm1, %xmm1      # wL^2
    addsd %xmm1, %xmm0      # u^2+v^2+w^2
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0      # 0.5 * (u^2+v^2+w^2)
    mulsd -16(%rbp), %xmm0  # rho * 0.5 * (u^2+v^2+w^2)
    addsd -64(%rbp), %xmm0  # + e
    movsd %xmm0, -144(%rbp) # EL
    
    # ER
    movsd -80(%rbp), %xmm0  # uR
    mulsd %xmm0, %xmm0
    movsd -88(%rbp), %xmm1  # vR
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1  # wR
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd -72(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    movsd %xmm0, -152(%rbp) # ER
    
    # Compute wave speeds: SL = min(uL - cL, uR - cR), SR = max(uL + cL, uR + cR)
    movsd -24(%rbp), %xmm0  # uL
    subsd -128(%rbp), %xmm0 # uL - cL
    movsd -80(%rbp), %xmm1  # uR
    subsd -136(%rbp), %xmm1 # uR - cR
    comisd %xmm0, %xmm1
    movsd %xmm0, %xmm2
    jbe .sl_is_first
    movsd %xmm1, %xmm2
.sl_is_first:
    movsd %xmm2, -160(%rbp) # SL
    
    movsd -24(%rbp), %xmm0  # uL
    addsd -128(%rbp), %xmm0 # uL + cL
    movsd -80(%rbp), %xmm1  # uR
    addsd -136(%rbp), %xmm1 # uR + cR
    comisd %xmm0, %xmm1
    movsd %xmm0, %xmm2
    jbe .sr_is_first
    movsd %xmm1, %xmm2
.sr_is_first:
    movsd %xmm2, -168(%rbp) # SR
    
    # Determine if we use HLLE or HLLC
    xor %r8d, %r8d          # flag for HLLE (0 = HLLC, 1 = HLLE)
    test %r15, %r15
    jz .skip_shock_check
    
    # Check shock[f] and shock[f+1]
    mov %r10, %rax
    mov (%rbx,%rax,8), %rcx
    test %rcx, %rcx
    jnz .use_hlle
    
    mov %r10, %rax
    add $1, %rax
    mov (%rbx,%rax,8), %rcx
    test %rcx, %rcx
    jz .skip_shock_check
    
.use_hlle:
    mov $1, %r8d
    
.skip_shock_check:
    # Now solve the Riemann problem
    test %r8d, %r8d
    jnz .riemann_hlle
    
    # HLLC solver
    jmp .riemann_hllc
    
.riemann_hlle:
    movsd -160(%rbp), %xmm0 # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .hlle_case_left
    
    movsd -168(%rbp), %xmm0 # SR
    comisd %xmm1, %xmm0
    jl .hlle_case_right
    
    # Middle case: compute (SR*FL - SL*FR + SR*SL*(UR - UL))/(SR - SL)
    jmp .hlle_case_middle
    
.hlle_case_left:
    # SL > 0: use left flux
    jmp .compute_left_flux
    
.hlle_case_right:
    # SR < 0: use right flux
    jmp .compute_right_flux
    
.hlle_case_middle:
    # Compute conserved vectors
    movsd -16(%rbp), %xmm0  # rhoL
    movsd %xmm0, -176(%rbp)
    movsd %xmm0, %xmm1
    mulsd -24(%rbp), %xmm1
    movsd %xmm1, -184(%rbp) # rho*uL
    movsd -16(%rbp), %xmm1
    mulsd -32(%rbp), %xmm1
    movsd %xmm1, -192(%rbp) # rho*vL
    movsd -16(%rbp), %xmm1
    mulsd -40(%rbp), %xmm1
    movsd %xmm1, -200(%rbp) # rho*wL
    movsd -144(%rbp), %xmm1
    movsd %xmm1, -208(%rbp) # EL
    
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    movsd %xmm0, %xmm1
    mulsd -80(%rbp), %xmm1
    movsd %xmm1, -224(%rbp) # rho*uR
    movsd -72(%rbp), %xmm1
    mulsd -88(%rbp), %xmm1
    movsd %xmm1, -232(%rbp) # rho*vR
    movsd -72(%rbp), %xmm1
    mulsd -96(%rbp), %xmm1
    movsd %xmm1, -240(%rbp) # rho*wR
    
    # Compute fluxes (inline for efficiency)
    # Left flux
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm0, %xmm1      # rho*u
    movsd %xmm1, 0(%rsp)    # flux_L[0]
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1      # u^2
    mulsd %xmm0, %xmm1      # rho*u^2
    addsd -48(%rbp), %xmm1  # + p
    movsd %xmm1, 8(%rsp)    # flux_L[1]
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, 16(%rsp)   # flux_L[2]
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, 24(%rsp)   # flux_L[3]
    
    movsd -144(%rbp), %xmm0
    addsd -48(%rbp), %xmm0  # E+p
    movsd -24(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)   # flux_L[4]
    
    # Right flux in temp area
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 40(%rsp)   # flux_R[0]
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -104(%rbp), %xmm1
    movsd %xmm1, 48(%rsp)   # flux_R[1]
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, 56(%rsp)   # flux_R[2]
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, 64(%rsp)   # flux_R[3]
    
    movsd -152(%rbp), %xmm0
    addsd -104(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 72(%rbp)   # flux_R[4]
    
    # Compute result: (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    movsd -160(%rbp), %xmm0 # SL
    movsd -168(%rbp), %xmm1 # SR
    subsd %xmm0, %xmm1      # SR - SL
    
    movsd -160(%rbp), %xmm2 # SL
    movsd -168(%rbp), %xmm3 # SR
    
    # flux[0] = (SR*FL[0] - SL*FR[0] + SR*SL*(UR[0]-UL[0]))/(SR-SL)
    movsd 0(%rsp), %xmm4    # FL[0]
    mulsd %xmm3, %xmm4      # SR*FL[0]
    movsd 40(%rsp), %xmm5   # FR[0]
    mulsd %xmm2, %xmm5      # SL*FR[0]
    subsd %xmm5, %xmm4      # SR*FL[0] - SL*FR[0]
    movsd -216(%rbp), %xmm5 # UR[0]
    subsd -176(%rbp), %xmm5 # UR[0] - UL[0]
    movsd %xmm2, %xmm6
    mulsd %xmm3, %xmm6      # SR*SL
    mulsd %xmm5, %xmm6      # SR*SL*(UR[0]-UL[0])
    addsd %xmm6, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -176(%rbp) # result[0]
    
    # Similarly for components 1-4
    # flux[1]
    movsd 8(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    movsd 48(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    subsd %xmm5, %xmm4
    movsd -224(%rbp), %xmm5
    subsd -184(%rbp), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -184(%rbp)
    
    # flux[2]
    movsd 16(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    movsd 56(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    subsd %xmm5, %xmm4
    movsd -232(%rbp), %xmm5
    subsd -192(%rbp), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -192(%rbp)
    
    # flux[3]
    movsd 24(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    movsd 64(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    subsd %xmm5, %xmm4
    movsd -240(%rbp), %xmm5
    subsd -200(%rbp), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -200(%rbp)
    
    # flux[4]
    movsd 32(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    movsd 72(%rbp), %xmm5
    mulsd %xmm2, %xmm5
    subsd %xmm5, %xmm4
    movsd -152(%rbp), %xmm5
    subsd -144(%rbp), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -208(%rbp)
    
    jmp .store_hlle_flux
    
.store_hlle_flux:
    mov %r10, %rax
    shl $3, %rax
    lea 0(%r11,%rax,5), %rcx # flux + 5*8*f
    
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 0(%rcx)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    
    inc %r10
    jmp .face_loop
    
.riemann_hllc:
    # HLLC Riemann solver
    movsd -160(%rbp), %xmm0 # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .hllc_left_state
    
    # SL < 0: need to compute contact speed
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    
    movsd -16(%rbp), %xmm0  # rhoL
    movsd -24(%rbp), %xmm1  # uL
    movsd -160(%rbp), %xmm2 # SL
    subsd %xmm1, %xmm2      # SL - uL
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3      # rhoL*uL
    mulsd %xmm2, %xmm3      # rhoL*uL*(SL-uL)
    
    movsd -72(%rbp), %xmm4  # rhoR
    movsd -80(%rbp), %xmm5  # uR
    movsd -168(%rbp), %xmm6 # SR
    subsd %xmm5, %xmm6      # SR - uR
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7      # rhoR*uR
    mulsd %xmm6, %xmm7      # rhoR*uR*(SR-uR)
    
    subsd %xmm3, %xmm7      # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    movsd -48(%rbp), %xmm8  # pL
    movsd -104(%rbp), %xmm9 # pR
    subsd %xmm9, %xmm8      # pL - pR
    addsd %xmm8, %xmm7      # numerator
    
    movsd -72(%rbp), %xmm10
    movsd -168(%rbp), %xmm11 # SR
    movsd -80(%rbp), %xmm12
    subsd %xmm12, %xmm11    # SR - uR
    mulsd %xmm10, %xmm11    # rhoR*(SR-uR)
    
    movsd -16(%rbp), %xmm13
    movsd -160(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    subsd %xmm1, %xmm0      # SL - uL
    mulsd %xmm13, %xmm0     # rhoL*(SL-uL)
    
    subsd %xmm0, %xmm11     # denominator
    divsd %xmm11, %xmm7     # qs
    movsd %xmm7, -176(%rbp) # qs
    
    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd -16(%rbp), %xmm0
    movsd -160(%rbp), %xmm1 # SL
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1      # SL-uL
    movsd -176(%rbp), %xmm3 # qs
    subsd %xmm2, %xmm3      # qs-uL
    mulsd %xmm1, %xmm0      # rhoL*(SL-uL)
    mulsd %xmm3, %xmm0      # rhoL*(SL-uL)*(qs-uL)
    addsd -48(%rbp), %xmm0  # + pL = ps
    movsd %xmm0, -184(%rbp) # ps
    
    # Check qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm7     # qs vs 0
    jl .hllc_qs_neg
    
.hllc_left_state:
    # Use left state
    movsd -160(%rbp), %xmm0 # S = SL
    movsd -24(%rbp), %xmm1  # uL
    subsd %xmm1, %xmm0      # S - uL
    movsd -176(%rbp), %xmm2 # qs (may not be computed yet for SL>=0 case)
    
    # For SL >= 0, qs = contact speed but we're using left flux
    jmp .compute_left_flux
    
.hllc_qs_neg:
    # qs < 0, check SR
    movsd -168(%rbp), %xmm0 # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .compute_right_flux
    
    # SR >= 0 and qs < 0: use right star state
    movsd -168(%rbp), %xmm0 # S = SR
    movsd -80(%rbp), %xmm1  # uR
    movsd -176(%rbp), %xmm2 # qs
    
    # r = (SR - uR) / (SR - qs)
    movsd -168(%rbp), %xmm3 # SR
    subsd %xmm1, %xmm3      # SR - uR
    subsd %xmm2, %xmm0      # SR - qs
    divsd %xmm0, %xmm3      # r
    
    # Compute right flux
    jmp .compute_right_flux
    
.compute_left_flux:
    # Left physical flux
    movsd -16(%rbp), %xmm0  # rhoL
    movsd -24(%rbp), %xmm1  # uL
    mulsd %xmm0, %xmm1      # rhoL*uL
    movsd %xmm1, -176(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1      # uL^2
    mulsd %xmm0, %xmm1      # rhoL*uL^2
    addsd -48(%rbp), %xmm1  # + pL
    movsd %xmm1, -184(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -32(%rbp), %xmm2  # vL
    mulsd %xmm0, %xmm1      # rhoL*uL
    mulsd %xmm2, %xmm1      # rhoL*uL*vL
    movsd %xmm1, -192(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -40(%rbp), %xmm2  # wL
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, -200(%rbp)
    
    movsd -144(%rbp), %xmm0 # EL
    addsd -48(%rbp), %xmm0  # EL + pL
    movsd -24(%rbp), %xmm1  # uL
    mulsd %xmm0, %xmm1      # (EL+pL)*uL
    movsd %xmm1, -208(%rbp)
    
    jmp .store_flux_result
    
.compute_right_flux:
    # Right physical flux
    movsd -72(%rbp), %xmm0  # rhoR
    movsd -80(%rbp), %xmm1  # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -104(%rbp), %xmm1
    movsd %xmm1, -184(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2  # vR
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, -192(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -96(%rbp), %xmm2  # wR
    mulsd %xmm0, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, -200(%rbp)
    
    movsd -152(%rbp), %xmm0 # ER
    addsd -104(%rbp), %xmm0
    movsd -80(%rbp), %xmm1  # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -208(%rbp)
    
    jmp .store_flux_result
    
.zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, -176(%rbp)
    movsd %xmm0, -184(%rbp)
    movsd %xmm0, -192(%rbp)
    movsd %xmm0, -200(%rbp)
    movsd %xmm0, -208(%rbp)
    
.store_flux_result:
    mov %r10, %rax
    shl $3, %rax
    lea 0(%r11,%rax,5), %rcx # flux + 5*8*f
    
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 0(%rcx)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    
    inc %r10
    jmp .face_loop
    
.done:
    add $240, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.align 8
.half: .double 0.5
