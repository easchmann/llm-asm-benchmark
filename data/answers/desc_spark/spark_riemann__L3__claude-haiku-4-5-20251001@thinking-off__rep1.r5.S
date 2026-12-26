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
    
    # Arguments (System V calling convention):
    # rdi: n, rsi: qm, rdx: qp, rcx: shock, r8: hybrid, xmm0: tiny, r9: flux
    
    mov %rdi, %r14          # n
    mov %rsi, %r12          # qm
    mov %rdx, %r13          # qp
    mov %rcx, %rbx          # shock
    mov %r8, %r15           # hybrid
    movsd %xmm0, -8(%rbp)   # tiny
    mov %r9, %r11           # flux
    xor %r10, %r10          # face counter
    
.face_loop:
    cmp %r14, %r10
    jge .done
    
    # Load left state (qp, cell f-1, at right face)
    mov %r10, %rax
    imul $56, %rax          # 7 * 8 = 56
    add %r13, %rax          # qp + 7*8*f
    
    movsd 0(%rax), %xmm1    # rhoL
    movsd 8(%rax), %xmm2    # uL
    movsd 16(%rax), %xmm3   # vL
    movsd 24(%rax), %xmm4   # wL
    movsd 32(%rax), %xmm5   # pL
    movsd 40(%rax), %xmm6   # gammaL
    movsd 48(%rax), %xmm7   # eL
    
    # Load right state (qm, cell f, at left face)
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax          # 7 * 8 = 56
    add %r12, %rax          # qm + 7*8*(f+1)
    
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
    
    # Check if any density or pressure is positive but below tiny
    movsd -16(%rbp), %xmm1  # rhoL
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm0, %xmm1
    jb .zero_flux
    
    movsd -72(%rbp), %xmm1  # rhoR
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm0, %xmm1
    jb .zero_flux
    
    movsd -48(%rbp), %xmm1  # pL
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm0, %xmm1
    jb .zero_flux
    
    movsd -104(%rbp), %xmm1 # pR
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm0, %xmm1
    jb .zero_flux
    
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
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm0
    jbe .sl_is_xmm0
    movsd %xmm1, %xmm2
.sl_is_xmm0:
    movsd %xmm2, -160(%rbp) # SL
    
    movsd -24(%rbp), %xmm0  # uL
    addsd -128(%rbp), %xmm0 # uL + cL
    movsd -80(%rbp), %xmm1  # uR
    addsd -136(%rbp), %xmm1 # uR + cR
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm0
    jbe .sr_is_xmm1
    movsd %xmm0, %xmm2
.sr_is_xmm1:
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
    test %r8d, %r8d
    jnz .riemann_hlle
    jmp .riemann_hllc
    
.riemann_hlle:
    movsd -160(%rbp), %xmm0 # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .hlle_case_left
    
    movsd -168(%rbp), %xmm0 # SR
    comisd %xmm1, %xmm0
    jl .hlle_case_right
    
    # Middle case: compute HLLE flux
    # (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    
    # Compute conserved vectors and fluxes
    # UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    # UR = (rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER)
    # FL = (rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    # FR = (rhoR*uR, rhoR*uR^2+pR, rhoR*uR*vR, rhoR*uR*wR, (ER+pR)*uR)
    
    movsd -160(%rbp), %xmm0 # SL
    movsd -168(%rbp), %xmm1 # SR
    subsd %xmm0, %xmm1      # SR - SL
    
    movsd -16(%rbp), %xmm2  # rhoL
    movsd -24(%rbp), %xmm3  # uL
    
    # FL[0] = rhoL * uL
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4      # rhoL*uL
    movsd %xmm4, -176(%rbp)
    
    # FL[1] = rhoL*uL^2 + pL
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm4      # uL^2
    mulsd %xmm2, %xmm4      # rhoL*uL^2
    addsd -48(%rbp), %xmm4  # + pL
    movsd %xmm4, -184(%rbp)
    
    # FL[2] = rhoL*uL*vL
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4      # rhoL*uL
    mulsd -32(%rbp), %xmm4  # *vL
    movsd %xmm4, -192(%rbp)
    
    # FL[3] = rhoL*uL*wL
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4      # rhoL*uL
    mulsd -40(%rbp), %xmm4  # *wL
    movsd %xmm4, -200(%rbp)
    
    # FL[4] = (EL+pL)*uL
    movsd -144(%rbp), %xmm4 # EL
    addsd -48(%rbp), %xmm4  # EL+pL
    mulsd %xmm3, %xmm4      # *uL
    movsd %xmm4, -208(%rbp)
    
    # FR[0] = rhoR*uR
    movsd -72(%rbp), %xmm2  # rhoR
    movsd -80(%rbp), %xmm3  # uR
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, -216(%rbp)
    
    # FR[1] = rhoR*uR^2 + pR
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm4
    mulsd %xmm2, %xmm4
    addsd -104(%rbp), %xmm4
    movsd %xmm4, -224(%rbp)
    
    # FR[2] = rhoR*uR*vR
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    mulsd -88(%rbp), %xmm4
    movsd %xmm4, -232(%rbp)
    
    # FR[3] = rhoR*uR*wR
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    mulsd -96(%rbp), %xmm4
    movsd %xmm4, -240(%rbp)
    
    # FR[4] = (ER+pR)*uR
    movsd -152(%rbp), %xmm4
    addsd -104(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, -248(%rbp)
    
    # Now compute (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    movsd -160(%rbp), %xmm0 # SL
    movsd -168(%rbp), %xmm1 # SR
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2      # SR - SL
    
    # Component 0
    movsd -176(%rbp), %xmm3 # FL[0]
    mulsd %xmm1, %xmm3
    movsd -216(%rbp), %xmm4 # FR[0]
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    
    movsd -72(%rbp), %xmm4  # rhoR
    subsd -16(%rbp), %xmm4  # rhoR - rhoL
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, -176(%rbp)
    
    # Component 1
    movsd -184(%rbp), %xmm3 # FL[1]
    mulsd %xmm1, %xmm3
    movsd -224(%rbp), %xmm4 # FR[1]
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    
    movsd -72(%rbp), %xmm4
    mulsd -80(%rbp), %xmm4  # rhoR*uR
    movsd -16(%rbp), %xmm5
    mulsd -24(%rbp), %xmm5  # rhoL*uL
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, -184(%rbp)
    
    # Component 2
    movsd -192(%rbp), %xmm3 # FL[2]
    mulsd %xmm1, %xmm3
    movsd -232(%rbp), %xmm4 # FR[2]
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    
    movsd -72(%rbp), %xmm4
    mulsd -88(%rbp), %xmm4  # rhoR*vR
    movsd -16(%rbp), %xmm5
    mulsd -32(%rbp), %xmm5  # rhoL*vL
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, -192(%rbp)
    
    # Component 3
    movsd -200(%rbp), %xmm3 # FL[3]
    mulsd %xmm1, %xmm3
    movsd -240(%rbp), %xmm4 # FR[3]
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    
    movsd -72(%rbp), %xmm4
    mulsd -96(%rbp), %xmm4  # rhoR*wR
    movsd -16(%rbp), %xmm5
    mulsd -40(%rbp), %xmm5  # rhoL*wL
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, -200(%rbp)
    
    # Component 4
    movsd -208(%rbp), %xmm3 # FL[4]
    mulsd %xmm1, %xmm3
    movsd -248(%rbp), %xmm4 # FR[4]
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    
    movsd -152(%rbp), %xmm4 # ER
    subsd -144(%rbp), %xmm4 # ER - EL
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, -208(%rbp)
    
    jmp .store_flux_result
    
.hlle_case_left:
    # SL > 0: use left flux
    movsd -16(%rbp), %xmm0  # rhoL
    movsd -24(%rbp), %xmm1  # uL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd %xmm0, %xmm1
    addsd -48(%rbp), %xmm1
    movsd %xmm1, -184(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -32(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -192(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -200(%rbp)
    
    movsd -144(%rbp), %xmm0
    addsd -48(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -208(%rbp)
    
    jmp .store_flux_result
    
.hlle_case_right:
    # SR < 0: use right flux
    movsd -72(%rbp), %xmm0  # rhoR
    movsd -80(%rbp), %xmm1  # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd %xmm0, %xmm1
    addsd -104(%rbp), %xmm1
    movsd %xmm1, -184(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd -88(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -192(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd -96(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -200(%rbp)
    
    movsd -152(%rbp), %xmm0
    addsd -104(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -208(%rbp)
    
    jmp .store_flux_result
    
.riemann_hllc:
    movsd -160(%rbp), %xmm0 # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .hllc_left_flux
    
    # SL < 0: compute contact speed
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    
    movsd -16(%rbp), %xmm0  # rhoL
    movsd -24(%rbp), %xmm1  # uL
    movsd -160(%rbp), %xmm2 # SL
    subsd %xmm1, %xmm2      # SL - uL
    movsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3      # rhoL*uL
    mulsd %xmm2, %xmm3      # rhoL*uL*(SL-uL)
    
    movsd -72(%rbp), %xmm4  # rhoR
    movsd -80(%rbp), %xmm5  # uR
    movsd -168(%rbp), %xmm6 # SR
    subsd %xmm5, %xmm6      # SR - uR
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7      # rhoR*uR
    mulsd %xmm6, %xmm7      # rhoR*uR*(SR-uR)
    
    subsd %xmm3, %xmm7      # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    movsd -48(%rbp), %xmm8  # pL
    movsd -104(%rbp), %xmm9 # pR
    subsd %xmm9, %xmm8      # pL - pR
    addsd %xmm8, %xmm7      # numerator for qs
    
    movsd -72(%rbp), %xmm10
    movsd -168(%rbp), %xmm11
    subsd -80(%rbp), %xmm11
    mulsd %xmm10, %xmm11    # rhoR*(SR-uR)
    
    movsd -16(%rbp), %xmm12
    movsd -160(%rbp), %xmm13
    subsd -24(%rbp), %xmm13
    mulsd %xmm12, %xmm13    # rhoL*(SL-uL)
    
    subsd %xmm13, %xmm11    # denominator for qs
    divsd %xmm11, %xmm7     # qs
    movsd %xmm7, -176(%rbp) # qs
    
    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd -16(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    subsd -24(%rbp), %xmm1  # SL-uL
    movsd -176(%rbp), %xmm2 # qs
    subsd -24(%rbp), %xmm2  # qs-uL
    mulsd %xmm1, %xmm0      # rhoL*(SL-uL)
    mulsd %xmm2, %xmm0      # rhoL*(SL-uL)*(qs-uL)
    addsd -48(%rbp), %xmm0  # + pL
    movsd %xmm0, -184(%rbp) # ps
    
    # Check qs
    movsd -176(%rbp), %xmm0 # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_qs_negative
    
    # qs >= 0: use left star state
    # For left state: S = SL
    movsd -160(%rbp), %xmm0 # S = SL
    movsd -24(%rbp), %xmm1  # uL
    subsd %xmm1, %xmm0      # S - uL
    movsd -176(%rbp), %xmm2 # qs
    subsd %xmm1, %xmm2      # qs - uL
    
    # r = (S - uL) / (S - qs) = (SL - uL) / (SL - qs)
    divsd %xmm2, %xmm0      # r
    movsd %xmm0, -192(%rbp) # r
    
    # Star state: (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs-p*u)/(S-qs))
    movsd -16(%rbp), %xmm1  # rhoL
    mulsd -192(%rbp), %xmm1 # rho*r
    
    movsd %xmm1, %xmm2
    mulsd -176(%rbp), %xmm2 # rho*r*qs
    
    movsd -16(%rbp), %xmm3
    mulsd -32(%rbp), %xmm3  # rho*vL
    mulsd -192(%rbp), %xmm3 # *r
    
    movsd -16(%rbp), %xmm4
    mulsd -40(%rbp), %xmm4  # rho*wL
    mulsd -192(%rbp), %xmm4 # *r
    
    # E*r + (ps*qs - p*u) / (S - qs)
    movsd -144(%rbp), %xmm5 # EL
    mulsd -192(%rbp), %xmm5 # E*r
    
    movsd -184(%rbp), %xmm6 # ps
    mulsd -176(%rbp), %xmm6 # ps*qs
    movsd -48(%rbp), %xmm7  # pL
    movsd -24(%rbp), %xmm8  # uL
    mulsd %xmm7, %xmm8      # p*u
    subsd %xmm8, %xmm6      # ps*qs - p*u
    
    movsd -160(%rbp), %xmm8 # SL
    movsd -176(%rbp), %xmm9 # qs
    subsd %xmm9, %xmm8      # SL - qs
    divsd %xmm8, %xmm6      # / (S - qs)
    addsd %xmm6, %xmm5      # + E*r
    
    # Now compute flux = left flux + S*(star - conserved)
    movsd -16(%rbp), %xmm6  # rhoL
    movsd -24(%rbp), %xmm7  # uL
    mulsd %xmm6, %xmm7      # rhoL*uL
    
    # flux[0] = rhoL*uL + SL*(rho*r - rhoL)
    movsd -160(%rbp), %xmm8 # SL
    movsd %xmm1, %xmm9
    subsd %xmm6, %xmm9      # rho*r - rhoL
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -176(%rbp)
    
    # flux[1] = rhoL*uL^2 + pL + SL*(rho*r*qs - rhoL*uL)
    movsd -16(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm7, %xmm7
    mulsd %xmm6, %xmm7
    addsd -48(%rbp), %xmm7
    
    movsd -160(%rbp), %xmm8
    movsd %xmm2, %xmm9
    movsd -16(%rbp), %xmm10
    movsd -24(%rbp), %xmm11
    mulsd %xmm10, %xmm11
    subsd %xmm11, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -184(%rbp)
    
    # flux[2] = rhoL*uL*vL + SL*(rho*v*r - rhoL*vL)
    movsd -16(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    movsd -32(%rbp), %xmm8
    mulsd %xmm6, %xmm7
    mulsd %xmm8, %xmm7
    
    movsd -160(%rbp), %xmm9
    movsd %xmm3, %xmm10
    movsd -16(%rbp), %xmm11
    movsd -32(%rbp), %xmm12
    mulsd %xmm11, %xmm12
    subsd %xmm12, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    movsd %xmm7, -192(%rbp)
    
    # flux[3] = rhoL*uL*wL + SL*(rho*w*r - rhoL*wL)
    movsd -16(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    movsd -40(%rbp), %xmm8
    mulsd %xmm6, %xmm7
    mulsd %xmm8, %xmm7
    
    movsd -160(%rbp), %xmm9
    movsd %xmm4, %xmm10
    movsd -16(%rbp), %xmm11
    movsd -40(%rbp), %xmm12
    mulsd %xmm11, %xmm12
    subsd %xmm12, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    movsd %xmm7, -200(%rbp)
    
    # flux[4] = (EL+pL)*uL + SL*(E*r + (ps*qs-p*u)/(S-qs) - EL)
    movsd -144(%rbp), %xmm6
    addsd -48(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    
    movsd -160(%rbp), %xmm8
    movsd %xmm5, %xmm9
    subsd -144(%rbp), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -208(%rbp)
    
    jmp .store_flux_result
    
.hllc_qs_negative:
    # qs < 0: check SR
    movsd -168(%rbp), %xmm0 # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_right_flux
    
    # SR >= 0 and qs < 0: use right star state
    movsd -168(%rbp), %xmm0 # S = SR
    movsd -80(%rbp), %xmm1  # uR
    subsd %xmm1, %xmm0      # S - uR
    movsd -176(%rbp), %xmm2 # qs
    subsd %xmm2, %xmm0      # SR - qs
    
    # r = (SR - uR) / (SR - qs)
    movsd -168(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    subsd %xmm4, %xmm3      # SR - uR
    divsd %xmm0, %xmm3      # r
    movsd %xmm3, -192(%rbp)
    
    # Star state with right side
    movsd -72(%rbp), %xmm1  # rhoR
    mulsd -192(%rbp), %xmm1 # rho*r
    
    movsd %xmm1, %xmm2
    mulsd -176(%rbp), %xmm2 # rho*r*qs
    
    movsd -72(%rbp), %xmm3
    mulsd -88(%rbp), %xmm3  # rho*vR
    mulsd -192(%rbp), %xmm3 # *r
    
    movsd -72(%rbp), %xmm4
    mulsd -96(%rbp), %xmm4  # rho*wR
    mulsd -192(%rbp), %xmm4 # *r
    
    # E*r + (ps*qs - p*u) / (S - qs)
    movsd -152(%rbp), %xmm5 # ER
    mulsd -192(%rbp), %xmm5 # E*r
    
    movsd -184(%rbp), %xmm6 # ps
    mulsd -176(%rbp), %xmm6 # ps*qs
    movsd -104(%rbp), %xmm7 # pR
    movsd -80(%rbp), %xmm8  # uR
    mulsd %xmm7, %xmm8      # p*u
    subsd %xmm8, %xmm6      # ps*qs - p*u
    
    movsd -168(%rbp), %xmm8 # SR
    movsd -176(%rbp), %xmm9 # qs
    subsd %xmm9, %xmm8      # SR - qs
    divsd %xmm8, %xmm6
    addsd %xmm6, %xmm5
    
    # Now compute flux = right flux + SR*(star - conserved)
    movsd -72(%rbp), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd %xmm6, %xmm7      # rhoR*uR
    
    # flux[0] = rhoR*uR + SR*(rho*r - rhoR)
    movsd -168(%rbp), %xmm8 # SR
    movsd %xmm1, %xmm9
    subsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -176(%rbp)
    
    # flux[1] = rhoR*uR^2 + pR + SR*(rho*r*qs - rhoR*uR)
    movsd -72(%rbp), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd %xmm7, %xmm7
    mulsd %xmm6, %xmm7
    addsd -104(%rbp), %xmm7
    
    movsd -168(%rbp), %xmm8
    movsd %xmm2, %xmm9
    movsd -72(%rbp), %xmm10
    movsd -80(%rbp), %xmm11
    mulsd %xmm10, %xmm11
    subsd %xmm11, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -184(%rbp)
    
    # flux[2] = rhoR*uR*vR + SR*(rho*v*r - rhoR*vR)
    movsd -72(%rbp), %xmm6
    movsd -80(%rbp), %xmm7
    movsd -88(%rbp), %xmm8
    mulsd %xmm6, %xmm7
    mulsd %xmm8, %xmm7
    
    movsd -168(%rbp), %xmm9
    movsd %xmm3, %xmm10
    movsd -72(%rbp), %xmm11
    movsd -88(%rbp), %xmm12
    mulsd %xmm11, %xmm12
    subsd %xmm12, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    movsd %xmm7, -192(%rbp)
    
    # flux[3] = rhoR*uR*wR + SR*(rho*w*r - rhoR*wR)
    movsd -72(%rbp), %xmm6
    movsd -80(%rbp), %xmm7
    movsd -96(%rbp), %xmm8
    mulsd %xmm6, %xmm7
    mulsd %xmm8, %xmm7
    
    movsd -168(%rbp), %xmm9
    movsd %xmm4, %xmm10
    movsd -72(%rbp), %xmm11
    movsd -96(%rbp), %xmm12
    mulsd %xmm11, %xmm12
    subsd %xmm12, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    movsd %xmm7, -200(%rbp)
    
    # flux[4] = (ER+pR)*uR + SR*(E*r - ER)
    movsd -152(%rbp), %xmm6
    addsd -104(%rbp), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    
    movsd -168(%rbp), %xmm8
    movsd %xmm5, %xmm9
    subsd -152(%rbp), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -208(%rbp)
    
    jmp .store_flux_result
    
.hllc_left_flux:
    # SL >= 0: use left flux
    movsd -16(%rbp), %xmm0  # rhoL
    movsd -24(%rbp), %xmm1  # uL
    mulsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd %xmm0, %xmm1
    addsd -48(%rbp), %xmm1
    movsd %xmm1, -184(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -32(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -192(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -200(%rbp)
    
    movsd -144(%rbp), %xmm0
    addsd -48(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -208(%rbp)
    
    jmp .store_flux_result
    
.hllc_right_flux:
    # SR < 0: use right flux
    movsd -72(%rbp), %xmm0  # rhoR
    movsd -80(%rbp), %xmm1  # uR
    mulsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd %xmm0, %xmm1
    addsd -104(%rbp), %xmm1
    movsd %xmm1, -184(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd -88(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -192(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd -96(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -200(%rbp)
    
    movsd -152(%rbp), %xmm0
    addsd -104(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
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
    imul $40, %rax          # 5 * 8 = 40
    add %r11, %rax          # flux + 5*8*f
    
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 0(%rax)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    
    inc %r10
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

.data
.align 8
.half: .double 0.5
