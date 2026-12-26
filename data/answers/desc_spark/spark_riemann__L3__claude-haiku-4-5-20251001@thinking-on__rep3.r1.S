.text
.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    # Save arguments
    movq %rdi, -8(%rbp)      # n
    movq %rsi, -16(%rbp)     # qm
    movq %rdx, -24(%rbp)     # qp
    movq %rcx, -32(%rbp)     # shock
    movsd %xmm0, -40(%rbp)   # tiny
    movq %r8, -48(%rbp)      # hybrid
    movq %r9, -56(%rbp)      # flux
    
    # Precompute 0.5
    movq $0x3fe0000000000000, %rax
    movq %rax, -64(%rbp)
    
    xorq %rbx, %rbx          # f counter
    
.Lface_loop:
    movq -8(%rbp), %r8
    cmpq %r8, %rbx
    jg .Ldone
    
    # Calculate offset indices
    movq %rbx, %rax
    imulq $56, %rax          # 7 * 8 bytes for left state (f*56)
    movq %rbx, %rcx
    addq $1, %rcx
    imulq $56, %rcx          # (f+1) * 56 for right state
    
    # Load left state from qp[7*f + v]
    movq -24(%rbp), %rsi
    addq %rax, %rsi
    movsd (%rsi), %xmm0      # rho_L
    movsd 8(%rsi), %xmm1     # u_L
    movsd 16(%rsi), %xmm2    # v_L
    movsd 24(%rsi), %xmm3    # w_L
    movsd 32(%rsi), %xmm4    # p_L
    movsd 40(%rsi), %xmm5    # gamma_L
    movsd 48(%rsi), %xmm6    # E_int_L
    
    movsd %xmm0, -72(%rbp)
    movsd %xmm1, -80(%rbp)
    movsd %xmm2, -88(%rbp)
    movsd %xmm3, -96(%rbp)
    movsd %xmm4, -104(%rbp)
    movsd %xmm5, -112(%rbp)
    movsd %xmm6, -120(%rbp)
    
    # Load right state from qm[7*(f+1) + v]
    movq -16(%rbp), %rsi
    addq %rcx, %rsi
    movsd (%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    movsd 16(%rsi), %xmm2
    movsd 24(%rsi), %xmm3
    movsd 32(%rsi), %xmm4
    movsd 40(%rsi), %xmm5
    movsd 48(%rsi), %xmm6
    
    movsd %xmm0, -128(%rbp)
    movsd %xmm1, -136(%rbp)
    movsd %xmm2, -144(%rbp)
    movsd %xmm3, -152(%rbp)
    movsd %xmm4, -160(%rbp)
    movsd %xmm5, -168(%rbp)
    movsd %xmm6, -176(%rbp)
    
    # Check tiny condition
    movsd -40(%rbp), %xmm0   # tiny
    xorpd %xmm15, %xmm15
    
    movsd -72(%rbp), %xmm1   # rho_L
    comisd %xmm15, %xmm1
    jbe .Lfill_zero
    comisd %xmm0, %xmm1
    jb .Lfill_zero
    
    movsd -128(%rbp), %xmm1  # rho_R
    comisd %xmm15, %xmm1
    jbe .Lfill_zero
    comisd %xmm0, %xmm1
    jb .Lfill_zero
    
    movsd -104(%rbp), %xmm1  # p_L
    comisd %xmm15, %xmm1
    jbe .Lfill_zero
    comisd %xmm0, %xmm1
    jb .Lfill_zero
    
    movsd -160(%rbp), %xmm1  # p_R
    comisd %xmm15, %xmm1
    jbe .Lfill_zero
    comisd %xmm0, %xmm1
    jb .Lfill_zero
    
    # Compute sound speeds: a = sqrt(gamma * p / rho)
    movsd -112(%rbp), %xmm0  # gamma_L
    movsd -104(%rbp), %xmm1  # p_L
    mulsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1   # rho_L
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -184(%rbp)  # a_L
    
    movsd -168(%rbp), %xmm0  # gamma_R
    movsd -160(%rbp), %xmm1  # p_R
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1  # rho_R
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -192(%rbp)  # a_R
    
    # Compute wave speeds SL, SR
    movsd -80(%rbp), %xmm0   # u_L
    movsd -184(%rbp), %xmm1  # a_L
    subsd %xmm1, %xmm0       # u_L - a_L
    
    movsd -136(%rbp), %xmm2  # u_R
    movsd -192(%rbp), %xmm3  # a_R
    subsd %xmm3, %xmm2       # u_R - a_R
    
    comisd %xmm2, %xmm0
    jle .Lsl_left
    movsd %xmm2, %xmm0
.Lsl_left:
    movsd %xmm0, -200(%rbp)  # SL
    
    movsd -80(%rbp), %xmm0   # u_L
    movsd -184(%rbp), %xmm1  # a_L
    addsd %xmm1, %xmm0       # u_L + a_L
    
    movsd -136(%rbp), %xmm2  # u_R
    movsd -192(%rbp), %xmm3  # a_R
    addsd %xmm3, %xmm2       # u_R + a_R
    
    comisd %xmm2, %xmm0
    jge .Lsr_left
    movsd %xmm2, %xmm0
.Lsr_left:
    movsd %xmm0, -208(%rbp)  # SR
    
    # Compute conserved vectors and physical fluxes
    # Left side U and F
    movsd -72(%rbp), %xmm0   # rho_L
    movsd -80(%rbp), %xmm1   # u_L
    movsd -88(%rbp), %xmm2   # v_L
    movsd -96(%rbp), %xmm3   # w_L
    movsd -120(%rbp), %xmm4  # E_int_L
    
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + E_int_L
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd -64(%rbp), %xmm6   # 0.5
    mulsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, -216(%rbp)  # E_L
    
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd %xmm0, -224(%rbp)  # U_L[0]
    movsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -232(%rbp)  # U_L[1]
    movsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -240(%rbp)  # U_L[2]
    movsd %xmm3, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -248(%rbp)  # U_L[3]
    movsd -216(%rbp), %xmm5
    movsd %xmm5, -256(%rbp)  # U_L[4]
    
    # F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)  # F_L[0]
    
    movsd -232(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)  # F_L[1]
    
    movsd -232(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)  # F_L[2]
    
    movsd -232(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)  # F_L[3]
    
    movsd -216(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)  # F_L[4]
    
    # Right side U and F (same pattern)
    movsd -128(%rbp), %xmm0  # rho_R
    movsd -136(%rbp), %xmm1  # u_R
    movsd -144(%rbp), %xmm2  # v_R
    movsd -152(%rbp), %xmm3  # w_R
    movsd -176(%rbp), %xmm4  # E_int_R
    
    # E_R
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, -304(%rbp)  # E_R
    
    # U_R
    movsd %xmm0, -312(%rbp)
    movsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -320(%rbp)
    movsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -328(%rbp)
    movsd %xmm3, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -336(%rbp)
    movsd -304(%rbp), %xmm5
    movsd %xmm5, -344(%rbp)
    
    # F_R
    movsd -320(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)
    
    movsd -320(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)
    
    movsd -320(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)
    
    movsd -320(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -376(%rbp)
    
    movsd -304(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -384(%rbp)
    
    # Check HLLE vs HLLC
    movq -48(%rbp), %r8
    cmpq $0, %r8
    je .Luse_hllc
    
    # Check shock flags
    movq -32(%rbp), %r8
    cmpq $0, %rbx
    je .Lcheck_shock_right
    movq -8(%rbx,%r8), %r9
    cmpq $1, %r9
    je .Luse_hlle
    
.Lcheck_shock_right:
    movq (%rbx,%r8), %r9
    cmpq $1, %r9
    je .Luse_hlle
    
.Luse_hllc:
    # HLLC flux
    movsd -200(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lleft_flux
    
    # Compute contact speed and pressure
    movsd -200(%rbp), %xmm0  # SL
    movsd -208(%rbp), %xmm1  # SR
    movsd -80(%rbp), %xmm2   # u_L
    movsd -136(%rbp), %xmm3  # u_R
    movsd -72(%rbp), %xmm4   # rho_L
    movsd -128(%rbp), %xmm5  # rho_R
    movsd -104(%rbp), %xmm6  # p_L
    movsd -160(%rbp), %xmm7  # p_R
    
    subsd %xmm2, %xmm0       # SL - u_L
    subsd %xmm3, %xmm1       # SR - u_R
    
    movsd %xmm4, %xmm8
    mulsd %xmm0, %xmm8       # rho_L * (SL - u_L)
    movsd %xmm5, %xmm9
    mulsd %xmm1, %xmm9       # rho_R * (SR - u_R)
    
    movsd %xmm8, %xmm10
    mulsd %xmm2, %xmm10
    mulsd %xmm4, %xmm10      # rho_L * u_L * (SL - u_L)
    
    movsd %xmm9, %xmm11
    mulsd %xmm3, %xmm11
    mulsd %xmm5, %xmm11      # rho_R * u_R * (SR - u_R)
    
    subsd %xmm11, %xmm10     # numerator for qs
    subsd %xmm7, %xmm6
    addsd %xmm6, %xmm10
    
    subsd %xmm9, %xmm8       # denominator
    divsd %xmm8, %xmm10      # qs
    movsd %xmm10, -392(%rbp)
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd -392(%rbp), %xmm1  # qs
    movsd -80(%rbp), %xmm2   # u_L
    subsd %xmm2, %xmm1
    movsd -200(%rbp), %xmm3
    subsd -80(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    movsd -72(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -104(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -400(%rbp)  # ps
    
    # Determine which side to use
    movsd -392(%rbp), %xmm0  # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .Lqs_negative
    
    # qs >= 0, use left side
    movsd -200(%rbp), %xmm0  # SL
    movsd %xmm0, -408(%rbp)  # S
    jmp .Lcompute_star
    
.Lqs_negative:
    movsd -208(%rbp), %xmm0  # SR
    comisd %xmm1, %xmm0
    jl .Lright_flux
    
    # qs < 0, SR >= 0, use right side
    movsd -208(%rbp), %xmm0  # SR
    movsd %xmm0, -408(%rbp)  # S
    
.Lcompute_star:
    # Compute star state and flux
    movsd -408(%rbp), %xmm0  # S
    movsd -80(%rbp), %xmm1   # u_L
    subsd %xmm1, %xmm0       # S - u_L
    
    movsd -392(%rbp), %xmm1  # qs
    movsd -408(%rbp), %xmm2  # S
    subsd %xmm1, %xmm2       # S - qs
    
    divsd %xmm2, %xmm0       # r = (S - u_L) / (S - qs)
    movsd %xmm0, -416(%rbp)  # r
    
    # Star state: (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/(S-qs))
    movsd -224(%rbp), %xmm1  # U_L[0] = rho_L
    movsd -416(%rbp), %xmm0
    mulsd %xmm1, %xmm0       # rho_L * r
    movsd %xmm0, -424(%rbp)
    
    movsd -416(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -392(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -432(%rbp)  # U*[1]
    
    movsd -240(%rbp), %xmm0  # U_L[2]
    movsd -416(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -440(%rbp)  # U*[2]
    
    movsd -248(%rbp), %xmm0  # U_L[3]
    movsd -416(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -448(%rbp)  # U*[3]
    
    movsd -256(%rbp), %xmm0  # E_L
    movsd -416(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -400(%rbp), %xmm1  # ps
    movsd -392(%rbp), %xmm2  # qs
    mulsd %xmm2, %xmm1
    movsd -104(%rbp), %xmm2  # p_L
    movsd -80(%rbp), %xmm3   # u_L
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    
    movsd -408(%rbp), %xmm2  # S
    movsd -392(%rbp), %xmm3  # qs
    subsd %xmm3, %xmm2       # S - qs
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -456(%rbp)  # U*[4] = E*
    
    # Flux = F_L + S * (U* - U_L)
    movsd -408(%rbp), %xmm0  # S
    movsd -424(%rbp), %xmm1  # U*[0]
    movsd -224(%rbp), %xmm2  # U_L[0]
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -264(%rbp), %xmm1  # F_L[0]
    addsd %xmm1, %xmm0
    
    movq %rbx, %rax
    imulq $40, %rax
    movq -56(%rbp), %rcx
    movsd %xmm0, (%rcx,%rax)
    
    # Similar for components 1-4
    movsd -408(%rbp), %xmm0
    movsd -432(%rbp), %xmm1
    movsd -232(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -272(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rcx,%rax)
    
    movsd -408(%rbp), %xmm0
    movsd -440(%rbp), %xmm1
    movsd -240(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -280(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rcx,%rax)
    
    movsd -408(%rbp), %xmm0
    movsd -448(%rbp), %xmm1
    movsd -248(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -288(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rcx,%rax)
    
    movsd -408(%rbp), %xmm0
    movsd -456(%rbp), %xmm1
    movsd -256(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -296(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx,%rax)
    
    jmp .Lnext_face
    
.Luse_hlle:
    movsd -200(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .Lleft_flux
    
    movsd -208(%rbp), %xmm0  # SR
    comisd %xmm1, %xmm0
    jl .Lright_flux
    
    # HLLE interpolation
    movsd -200(%rbp), %xmm8  # SL
    movsd -208(%rbp), %xmm9  # SR
    
    movq %rbx, %rax
    imulq $40, %rax
    movq -56(%rbp), %rcx
    
    # For each component
    movsd -264(%rbp), %xmm0  # F_L[0]
    mulsd %xmm9, %xmm0
    movsd -352(%rbp), %xmm1  # F_R[0]
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -224(%rbp), %xmm1  # U_L[0]
    movsd -312(%rbp), %xmm2  # U_R[0]
    subsd %xmm1, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    addsd %xmm2, %xmm0
    
    subsd %xmm8, %xmm9
    divsd %xmm9, %xmm0
    movsd %xmm0, (%rcx,%rax)
    
    # Repeat for other 4 components
    movsd -200(%rbp), %xmm8
    movsd -208(%rbp), %xmm9
    
    movsd -272(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    movsd -360(%rbp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -232(%rbp), %xmm1
    movsd -320(%rbp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    addsd %xmm2, %xmm0
    
    movsd -208(%rbp), %xmm1
    movsd -200(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%rcx,%rax)
    
    movsd -200(%rbp), %xmm8
    movsd -208(%rbp), %xmm9
    
    movsd -280(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    movsd -368(%rbp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -240(%rbp), %xmm1
    movsd -328(%rbp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    addsd %xmm2, %xmm0
    
    subsd %xmm8, %xmm9
    divsd %xmm9, %xmm0
    movsd %xmm0, 16(%rcx,%rax)
    
    movsd -200(%rbp), %xmm8
    movsd -208(%rbp), %xmm9
    
    movsd -288(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    movsd -376(%rbp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -248(%rbp), %xmm1
    movsd -336(%rbp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    addsd %xmm2, %xmm0
    
    subsd %xmm8, %xmm9
    divsd %xmm9, %xmm0
    movsd %xmm0, 24(%rcx,%rax)
    
    movsd -200(%rbp), %xmm8
    movsd -208(%rbp), %xmm9
    
    movsd -296(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    movsd -384(%rbp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -256(%rbp), %xmm1
    movsd -344(%rbp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    addsd %xmm2, %xmm0
    
    subsd %xmm8, %xmm9
    divsd %xmm9, %xmm0
    movsd %xmm0, 32(%rcx,%rax)
    
    jmp .Lnext_face
    
.Lleft_flux:
    movq %rbx, %rax
    imulq $40, %rax
    movq -56(%rbp), %rcx
    
    movsd -264(%rbp), %xmm0
    movsd %xmm0, (%rcx,%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 8(%rcx,%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 16(%rcx,%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 24(%rcx,%rax)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 32(%rcx,%rax)
    
    jmp .Lnext_face
    
.Lright_flux:
    movq %rbx, %rax
    imulq $40, %rax
    movq -56(%rbp), %rcx
    
    movsd -352(%rbp), %xmm0
    movsd %xmm0, (%rcx,%rax)
    movsd -360(%rbp), %xmm0
    movsd %xmm0, 8(%rcx,%rax)
    movsd -368(%rbp), %xmm0
    movsd %xmm0, 16(%rcx,%rax)
    movsd -376(%rbp), %xmm0
    movsd %xmm0, 24(%rcx,%rax)
    movsd -384(%rbp), %xmm0
    movsd %xmm0, 32(%rcx,%rax)
    
    jmp .Lnext_face
    
.Lfill_zero:
    xorpd %xmm0, %xmm0
    movq %rbx, %rax
    imulq $40, %rax
    movq -56(%rbp), %rcx
    
    movsd %xmm0, (%rcx,%rax)
    movsd %xmm0, 8(%rcx,%rax)
    movsd %xmm0, 16(%rcx,%rax)
    movsd %xmm0, 24(%rcx,%rax)
    movsd %xmm0, 32(%rcx,%rax)
    
.Lnext_face:
    incq %rbx
    jmp .Lface_loop
    
.Ldone:
    addq $512, %rsp
    popq %rbp
    ret
