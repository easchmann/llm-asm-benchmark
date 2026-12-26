.section .text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # tiny on stack
    mov %r9, -16(%rbp)       # flux on stack (from stack arg)
    mov 16(%rbp), %rax
    mov %rax, -24(%rbp)      # flux = arg at 16(%rbp)
    
    xor %r10, %r10           # r10 = f (face counter)
    
.loop_faces:
    cmp %r10, %r12
    jl .end_function
    
    # Get left state from qp[7*(f)] = qp[7*f]
    lea (%r14), %rax
    mov %r10, %rcx
    imul $56, %rcx           # 7*8
    add %rcx, %rax           # rax points to left state
    
    # Get right state from qm[7*(f+1)] = qm[7*(f+1)]
    lea (%r13), %rdx
    mov %r10, %rcx
    add $1, %rcx
    imul $56, %rcx
    add %rcx, %rdx           # rdx points to right state
    
    # Load left state
    movsd (%rax), %xmm0      # rho_L
    movsd 8(%rax), %xmm1     # u_L
    movsd 16(%rax), %xmm2    # v_L
    movsd 24(%rax), %xmm3    # w_L
    movsd 32(%rax), %xmm4    # p_L
    movsd 40(%rax), %xmm5    # gamma_L
    movsd 48(%rax), %xmm6    # e_L
    
    movsd %xmm0, -32(%rbp)   # rho_L
    movsd %xmm1, -40(%rbp)   # u_L
    movsd %xmm2, -48(%rbp)   # v_L
    movsd %xmm3, -56(%rbp)   # w_L
    movsd %xmm4, -64(%rbp)   # p_L
    movsd %xmm5, -72(%rbp)   # gamma_L
    movsd %xmm6, -80(%rbp)   # e_L
    
    # Load right state
    movsd (%rdx), %xmm0      # rho_R
    movsd 8(%rdx), %xmm1     # u_R
    movsd 16(%rdx), %xmm2    # v_R
    movsd 24(%rdx), %xmm3    # w_R
    movsd 32(%rdx), %xmm4    # p_R
    movsd 40(%rdx), %xmm5    # gamma_R
    movsd 48(%rdx), %xmm6    # e_R
    
    movsd %xmm0, -88(%rbp)   # rho_R
    movsd %xmm1, -96(%rbp)   # u_R
    movsd %xmm2, -104(%rbp)  # v_R
    movsd %xmm3, -112(%rbp)  # w_R
    movsd %xmm4, -120(%rbp)  # p_R
    movsd %xmm5, -128(%rbp)  # gamma_R
    movsd %xmm6, -136(%rbp)  # e_R
    
    # Check tiny condition
    movsd -8(%rbp), %xmm7    # tiny
    movsd -32(%rbp), %xmm0
    comisd %xmm7, %xmm0
    ja .not_tiny_l
    comisd $0.0, %xmm0
    ja .zero_flux
.not_tiny_l:
    movsd -88(%rbp), %xmm0
    comisd %xmm7, %xmm0
    ja .not_tiny_r
    comisd $0.0, %xmm0
    ja .zero_flux
.not_tiny_r:
    
    movsd -64(%rbp), %xmm0
    comisd %xmm7, %xmm0
    ja .not_tiny_pl
    comisd $0.0, %xmm0
    ja .zero_flux
.not_tiny_pl:
    movsd -120(%rbp), %xmm0
    comisd %xmm7, %xmm0
    ja .not_tiny_pr
    comisd $0.0, %xmm0
    ja .zero_flux
.not_tiny_pr:
    
    # Compute sound speeds
    movsd -72(%rbp), %xmm0   # gamma_L
    movsd -64(%rbp), %xmm1   # p_L
    mulsd %xmm1, %xmm0       # gamma_L * p_L
    movsd -32(%rbp), %xmm2   # rho_L
    divsd %xmm2, %xmm0       # gamma_L * p_L / rho_L
    sqrtsd %xmm0, %xmm0      # c_L
    movsd %xmm0, -144(%rbp)  # c_L
    
    movsd -128(%rbp), %xmm0  # gamma_R
    movsd -120(%rbp), %xmm1  # p_R
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm2   # rho_R
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0      # c_R
    movsd %xmm0, -152(%rbp)  # c_R
    
    # Total energies
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -40(%rbp), %xmm1   # u_L
    movsd -48(%rbp), %xmm2   # v_L
    movsd -56(%rbp), %xmm3   # w_L
    movsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4       # u_L^2
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5       # v_L^2
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm3, %xmm5       # w_L^2
    addsd %xmm5, %xmm4       # u_L^2 + v_L^2 + w_L^2
    mulsd %xmm0, %xmm4       # rho_L * (u^2 + v^2 + w^2)
    movsd $0.5, %xmm5
    mulsd %xmm5, %xmm4       # 0.5 * rho_L * (u^2 + v^2 + w^2)
    movsd -80(%rbp), %xmm5   # e_L
    addsd %xmm5, %xmm4       # E_L
    movsd %xmm4, -160(%rbp)  # E_L
    
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -96(%rbp), %xmm1   # u_R
    movsd -104(%rbp), %xmm2  # v_R
    movsd -112(%rbp), %xmm3  # w_R
    movsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    movsd $0.5, %xmm5
    mulsd %xmm5, %xmm4
    movsd -136(%rbp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, -168(%rbp)  # E_R
    
    # Wave speeds: SL = min(u_L - c_L, u_R - c_R), SR = max(u_L + c_L, u_R + c_R)
    movsd -40(%rbp), %xmm0   # u_L
    movsd -144(%rbp), %xmm1  # c_L
    subsd %xmm1, %xmm0       # u_L - c_L
    movsd -96(%rbp), %xmm2   # u_R
    movsd -152(%rbp), %xmm3  # c_R
    subsd %xmm3, %xmm2       # u_R - c_R
    movsd %xmm0, %xmm4
    comisd %xmm2, %xmm4
    jbe .sl_is_l
    movsd %xmm2, %xmm0
.sl_is_l:
    movsd %xmm0, -176(%rbp)  # SL
    
    movsd -40(%rbp), %xmm0   # u_L
    movsd -144(%rbp), %xmm1  # c_L
    addsd %xmm1, %xmm0       # u_L + c_L
    movsd -96(%rbp), %xmm2   # u_R
    movsd -152(%rbp), %xmm3  # c_R
    addsd %xmm3, %xmm2       # u_R + c_R
    movsd %xmm0, %xmm4
    comisd %xmm2, %xmm4
    jae .sr_is_l
    movsd %xmm2, %xmm0
.sr_is_l:
    movsd %xmm0, -184(%rbp)  # SR
    
    # Check if hybrid HLLE or HLLC
    cmp $0, %rbx
    je .use_hllc
    mov %r10, %rax
    mov (%r15, %rax, 8), %rcx    # shock[f]
    cmp $0, %rcx
    jne .use_hlle
    mov %r10, %rax
    sub $1, %rax
    cmp $-1, %rax
    je .use_hllc
    mov (%r15, %rax, 8), %rcx    # shock[f-1]
    cmp $0, %rcx
    je .use_hllc
    
.use_hlle:
    # HLLE flux
    movsd -176(%rbp), %xmm0  # SL
    comisd $0.0, %xmm0
    ja .hlle_left_flux
    
    movsd -184(%rbp), %xmm0  # SR
    comisd $0.0, %xmm0
    jb .hlle_right_flux
    
    # Middle state HLLE
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -40(%rbp), %xmm1   # u_L
    movsd -176(%rbp), %xmm2  # SL
    subsd %xmm1, %xmm2       # SL - u_L
    mulsd %xmm2, %xmm0       # rho_L(SL - u_L)
    movsd %xmm0, -192(%rbp)  # temp
    
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -96(%rbp), %xmm1   # u_R
    movsd -184(%rbp), %xmm2  # SR
    subsd %xmm1, %xmm2       # SR - u_R
    mulsd %xmm2, %xmm0       # rho_R(SR - u_R)
    movsd %xmm0, -200(%rbp)  # temp
    
    movsd -192(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    subsd %xmm1, %xmm0       # rho_L(SL-u_L) - rho_R(SR-u_R)
    
    movsd -184(%rbp), %xmm1  # SR
    movsd -176(%rbp), %xmm2  # SL
    subsd %xmm2, %xmm1       # SR - SL
    
    divsd %xmm1, %xmm0
    
    movsd -184(%rbp), %xmm1  # SR
    movsd -176(%rbp), %xmm2  # SL
    movsd -32(%rbp), %xmm3   # rho_L
    movsd -40(%rbp), %xmm4   # u_L
    movsd -160(%rbp), %xmm5  # E_L
    movsd -96(%rbp), %xmm6   # u_R
    movsd -88(%rbp), %xmm7   # rho_R
    
    # flux_hlle = (SR * flux_L - SL * flux_R + SR*SL*(U_R - U_L))/(SR - SL)
    movsd -64(%rbp), %xmm8   # p_L
    movsd -120(%rbp), %xmm9  # p_R
    
    # flux_L[0] = rho_L * u_L
    movsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10
    
    # flux_R[0] = rho_R * u_R
    movsd %xmm7, %xmm11
    mulsd %xmm6, %xmm11
    
    movsd %xmm1, %xmm12
    mulsd %xmm10, %xmm12     # SR * flux_L[0]
    movsd %xmm2, %xmm13
    mulsd %xmm11, %xmm13     # SL * flux_R[0]
    subsd %xmm13, %xmm12     # SR*flux_L[0] - SL*flux_R[0]
    
    # SR * SL * (U_R[0] - U_L[0]) = SR*SL*(rho_R - rho_L)
    movsd %xmm1, %xmm13
    mulsd %xmm2, %xmm13      # SR * SL
    movsd %xmm7, %xmm14
    subsd %xmm3, %xmm14      # rho_R - rho_L
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm12
    
    movsd -184(%rbp), %xmm14
    movsd -176(%rbp), %xmm15
    subsd %xmm15, %xmm14
    divsd %xmm14, %xmm12
    jmp .hlle_store
    
.hlle_left_flux:
    # flux = flux_L
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -40(%rbp), %xmm1   # u_L
    movsd -64(%rbp), %xmm2   # p_L
    movsd -48(%rbp), %xmm3   # v_L
    movsd -56(%rbp), %xmm4   # w_L
    movsd -160(%rbp), %xmm5  # E_L
    
    # flux[0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -208(%rbp)
    
    # flux[1] = rho*u*u + p
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -216(%rbp)
    
    # flux[2] = rho*u*v
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -224(%rbp)
    
    # flux[3] = rho*u*w
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -232(%rbp)
    
    # flux[4] = (E+p)*u
    movsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -240(%rbp)
    
    jmp .store_flux
    
.hlle_right_flux:
    # flux = flux_R
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -96(%rbp), %xmm1   # u_R
    movsd -120(%rbp), %xmm2  # p_R
    movsd -104(%rbp), %xmm3  # v_R
    movsd -112(%rbp), %xmm4  # w_R
    movsd -168(%rbp), %xmm5  # E_R
    
    # flux[0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -208(%rbp)
    
    # flux[1] = rho*u*u + p
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -216(%rbp)
    
    # flux[2] = rho*u*v
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -224(%rbp)
    
    # flux[3] = rho*u*w
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -232(%rbp)
    
    # flux[4] = (E+p)*u
    movsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -240(%rbp)
    
    jmp .store_flux
    
.hlle_store:
    movsd %xmm12, -208(%rbp)
    jmp .store_flux
    
.use_hllc:
    # HLLC solver
    movsd -176(%rbp), %xmm0  # SL
    comisd $0.0, %xmm0
    jae .hllc_left
    
    # Compute contact speed and pressure
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -96(%rbp), %xmm1   # u_R
    movsd -184(%rbp), %xmm2  # SR
    subsd %xmm1, %xmm2       # SR - u_R
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3       # rho_R(SR - u_R)
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4       # rho_R*u_R(SR - u_R)
    
    movsd -32(%rbp), %xmm5   # rho_L
    movsd -40(%rbp), %xmm6   # u_L
    movsd -176(%rbp), %xmm7  # SL
    subsd %xmm6, %xmm7       # SL - u_L
    movsd %xmm5, %xmm8
    mulsd %xmm7, %xmm8       # rho_L(SL - u_L)
    movsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9       # rho_L*u_L(SL - u_L)
    
    subsd %xmm9, %xmm4       # rho_R*u_R(SR-u_R) - rho_L*u_L(SL-u_L)
    
    movsd -64(%rbp), %xmm9   # p_L
    movsd -120(%rbp), %xmm10 # p_R
    subsd %xmm10, %xmm9      # p_L - p_R
    addsd %xmm9, %xmm4       # numerator
    
    movsd %xmm3, %xmm10
    subsd %xmm8, %xmm10      # rho_R(SR-u_R) - rho_L(SL-u_L)
    divsd %xmm10, %xmm4
    movsd %xmm4, -248(%rbp)  # qs
    
    # Contact pressure ps = rho_L(SL-u_L)(qs-u_L) + p_L
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -176(%rbp), %xmm1  # SL
    movsd -40(%rbp), %xmm2   # u_L
    subsd %xmm2, %xmm1       # SL - u_L
    mulsd %xmm1, %xmm0       # rho_L(SL-u_L)
    movsd -248(%rbp), %xmm1  # qs
    subsd %xmm2, %xmm1       # qs - u_L
    mulsd %xmm1, %xmm0       # rho_L(SL-u_L)(qs-u_L)
    movsd -64(%rbp), %xmm1   # p_L
    addsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)  # ps
    
    # Check which side to use
    movsd -248(%rbp), %xmm0  # qs
    comisd $0.0, %xmm0
    jae .hllc_use_left
    
    movsd -184(%rbp), %xmm0  # SR
    comisd $0.0, %xmm0
    jb .hllc_right
    
.hllc_use_right:
    # Use right side with S = SR
    movsd -184(%rbp), %xmm0  # SR
    movsd %xmm0, -264(%rbp)  # S
    movsd -96(%rbp), %xmm1   # u_R
    subsd %xmm1, %xmm0       # S - u_R
    
    movsd -248(%rbp), %xmm1  # qs
    movsd -96(%rbp), %xmm2   # u_R
    subsd %xmm2, %xmm1       # qs - u_R
    divsd %xmm1, %xmm0       # r
    movsd %xmm0, -272(%rbp)  # r
    
    # Compute star state and flux
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -272(%rbp), %xmm1  # r
    mulsd %xmm1, %xmm0       # density*r
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -272(%rbp), %xmm2  # r
    mulsd %xmm2, %xmm1       # rho_R*r
    movsd -248(%rbp), %xmm2  # qs
    mulsd %xmm2, %xmm1       # density*r*qs
    
    movsd -88(%rbp), %xmm2   # rho_R
    movsd -272(%rbp), %xmm3  # r
    mulsd %xmm3, %xmm2       # rho_R*r
    movsd -104(%rbp), %xmm3  # v_R
    mulsd %xmm3, %xmm2       # density*v*r
    
    movsd -88(%rbp), %xmm3   # rho_R
    movsd -272(%rbp), %xmm4  # r
    mulsd %xmm4, %xmm3       # rho_R*r
    movsd -112(%rbp), %xmm4  # w_R
    mulsd %xmm4, %xmm3       # density*w*r
    
    movsd -168(%rbp), %xmm4  # E_R
    movsd -272(%rbp), %xmm5  # r
    mulsd %xmm5, %xmm4       # E*r
    movsd -256(%rbp), %xmm5  # ps
    movsd -248(%rbp), %xmm6  # qs
    mulsd %xmm6, %xmm5       # ps*qs
    movsd -120(%rbp), %xmm6  # p_R
    movsd -96(%rbp), %xmm7   # u_R
    mulsd %xmm7, %xmm6       # p_R*u_R
    subsd %xmm6, %xmm5       # ps*qs - p_R*u_R
    movsd -264(%rbp), %xmm6  # S
    movsd -248(%rbp), %xmm7  # qs
    subsd %xmm7, %xmm6       # S - qs
    divsd %xmm6, %xmm5       # (ps*qs - p_R*u_R)/(S - qs)
    addsd %xmm5, %xmm4       # E*r + (ps*qs - p_R*u_R)/(S - qs)
    
    # Compute physical flux for right side
    movsd -88(%rbp), %xmm5   # rho_R
    movsd -96(%rbp), %xmm6   # u_R
    movsd -120(%rbp), %xmm7  # p_R
    movsd -104(%rbp), %xmm8  # v_R
    movsd -112(%rbp), %xmm9  # w_R
    movsd -168(%rbp), %xmm10 # E_R
    
    # flux_R[0] = rho_R * u_R
    movsd %xmm5, %xmm11
    mulsd %xmm6, %xmm11
    
    # flux_R[1] = rho_R*u_R*u_R + p_R
    movsd %xmm5, %xmm12
    mulsd %xmm6, %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm7, %xmm12
    
    # flux_R[2] = rho_R*u_R*v_R
    movsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13
    mulsd %xmm8, %xmm13
    
    # flux_R[3] = rho_R*u_R*w_R
    movsd %xmm5, %xmm14
    mulsd %xmm6, %xmm14
    mulsd %xmm9, %xmm14
    
    # flux_R[4] = (E_R + p_R)*u_R
    movsd %xmm10, %xmm15
    addsd %xmm7, %xmm15
    mulsd %xmm6, %xmm15
    
    # flux = flux_R + S * (U_star - U_R)
    # U_star = (density*r, density*r*qs, density*v*r, density*w*r, E_star)
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    
    # (U_star[0] - U_R[0]) = rho_R*r - rho_R = rho_R(r-1)
    movsd -88(%rbp), %xmm5
    movsd -272(%rbp), %xmm6
    subsd $1.0, %xmm6
    mulsd %xmm6, %xmm5
    movsd -264(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm11
    movsd %xmm11, -280(%rbp)
    
    jmp .hllc_compute_rest
    
.hllc_use_left:
    # Use left side with S = SL
    movsd -176(%rbp), %xmm0  # SL
    movsd %xmm0, -264(%rbp)  # S
    movsd -40(%rbp), %xmm1   # u_L
    subsd %xmm1, %xmm0       # S - u_L
    
    movsd -248(%rbp), %xmm1  # qs
    movsd -40(%rbp), %xmm2   # u_L
    subsd %xmm2, %xmm1       # qs - u_L
    divsd %xmm1, %xmm0       # r
    movsd %xmm0, -272(%rbp)  # r
    
    # Compute physical flux for left side first
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -40(%rbp), %xmm1   # u_L
    movsd -64(%rbp), %xmm2   # p_L
    movsd -48(%rbp), %xmm3   # v_L
    movsd -56(%rbp), %xmm4   # w_L
    movsd -160(%rbp), %xmm5  # E_L
    
    # flux_L[0] = rho_L * u_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)  # flux[0] temp
    
    # flux_L[1] = rho_L*u_L*u_L + p_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -288(%rbp)
    
    # flux_L[2] = rho_L*u_L*v_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -296(%rbp)
    
    # flux_L[3] = rho_L*u_L*w_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -304(%rbp)
    
    # flux_L[4] = (E_L + p_L)*u_L
    movsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    # U_star[0] = density*r = rho_L*r
    movsd -32(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    # flux[0] = flux_L[0] + S * (U_star[0] - U_L[0])
    # U_star[0] = rho_L*r, U_L[0] = rho_L
    movsd -32(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    subsd $1.0, %xmm2
    mulsd %xmm2, %xmm1
    movsd -264(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    movsd -280(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -280(%rbp)
    
.hllc_compute_rest:
    # For HLLC momentum and energy fluxes
    movsd -272(%rbp), %xmm0  # r
    movsd -248(%rbp), %xmm1  # qs
    movsd -256(%rbp), %xmm2  # ps
    movsd -264(%rbp), %xmm3  # S
    
    # Get original conserved vectors and fluxes based on which side
    movsd -248(%rbp), %xmm4  # qs
    comisd $0.0, %xmm4
    jae .hllc_rest_left
    
    movsd -184(%rbp), %xmm4  # SR
    comisd $0.0, %xmm4
    jb .hllc_rest_right
    
    # Right side was used above, now compute full star state
    movsd -88(%rbp), %xmm4   # rho_R
    movsd -272(%rbp), %xmm5  # r
    mulsd %xmm5, %xmm4
    
    movsd -88(%rbp), %xmm5
    movsd -272(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd -248(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -88(%rbp), %xmm6
    movsd -272(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    movsd -104(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd -88(%rbp), %xmm7
    movsd -272(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    movsd -112(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd -168(%rbp), %xmm8
    movsd -272(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd -256(%rbp), %xmm9
    movsd -248(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    movsd -120(%rbp), %xmm10
    movsd -96(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    subsd %xmm10, %xmm9
    movsd -264(%rbp), %xmm10
    movsd -248(%rbp), %xmm11
    subsd %xmm11, %xmm10
    divsd %xmm10, %xmm9
    addsd %xmm9, %xmm8
    
    # Right side flux computation (already computed above)
    movsd -88(%rbp), %xmm9
    movsd -96(%rbp), %xmm10
    movsd -120(%rbp), %xmm11
    movsd -104(%rbp), %xmm12
    movsd -112(%rbp), %xmm13
    movsd -168(%rbp), %xmm14
    
    movsd %xmm9, %xmm15
    mulsd %xmm10, %xmm15
    
    movsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm11, %xmm0
    
    movsd %xmm9, %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm12, %xmm1
    
    movsd %xmm9, %xmm2
    mulsd %xmm10, %xmm2
    mulsd %xmm13, %xmm2
    
    movsd %xmm14, %xmm3
    addsd %xmm11, %xmm3
    mulsd %xmm10, %xmm3
    
    # Add S * (U_star - U_R)
    movsd -264(%rbp), %xmm10
    movsd %xmm5, %xmm9
    movsd -88(%rbp), %xmm11
    movsd -96(%rbp), %xmm12
    mulsd %xmm12, %xmm11
    subsd %xmm11, %xmm9
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm0
    
    movsd -264(%rbp), %xmm9
    movsd %xmm6, %xmm10
    movsd -88(%rbp), %xmm11
    movsd -104(%rbp), %xmm12
    mulsd %xmm12, %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm1
    
    movsd -264(%rbp), %xmm9
    movsd %xmm7, %xmm10
    movsd -88(%rbp), %xmm11
    movsd -112(%rbp), %xmm12
    mulsd %xmm12, %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm2
    
    movsd -264(%rbp), %xmm9
    movsd %xmm8, %xmm10
    movsd -168(%rbp), %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm3
    
    movsd %xmm15, -280(%rbp)
    movsd %xmm0, -288(%rbp)
    movsd %xmm1, -296(%rbp)
    movsd %xmm2, -304(%rbp)
    movsd %xmm3, -312(%rbp)
    jmp .store_flux
    
.hllc_rest_left:
    # Left side was used, compute star state and adjustments
    movsd -32(%rbp), %xmm4
    movsd -272(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    
    movsd -32(%rbp), %xmm5
    movsd -272(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd -248(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -32(%rbp), %xmm6
    movsd -272(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    movsd -48(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd -32(%rbp), %xmm7
    movsd -272(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    movsd -56(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd -160(%rbp), %xmm8
    movsd -272(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd -256(%rbp), %xmm9
    movsd -248(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    movsd -64(%rbp), %xmm10
    movsd -40(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    subsd %xmm10, %xmm9
    movsd -264(%rbp), %xmm10
    movsd -248(%rbp), %xmm11
    subsd %xmm11, %xmm10
    divsd %xmm10, %xmm9
    addsd %xmm9, %xmm8
    
    # Left flux computation (computed earlier)
    movsd -280(%rbp), %xmm9
    movsd -288(%rbp), %xmm10
    movsd -296(%rbp), %xmm11
    movsd -304(%rbp), %xmm12
    movsd -312(%rbp), %xmm13
    
    # Already computed in .hllc_use_left so skip
    jmp .store_flux
    
.hllc_rest_right:
    # SR < 0, use right flux
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    movsd -168(%rbp), %xmm5
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -288(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -296(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -304(%rbp)
    
    movsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .store_flux
    
.hllc_left:
    # SL >= 0, use left physical flux
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    movsd -64(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    movsd -56(%rbp), %xmm4
    movsd -160(%rbp), %xmm5
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -288(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -296(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -304(%rbp)
    
    movsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .store_flux
    
.hllc_right:
    # SR < 0, use right physical flux
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    movsd -168(%rbp), %xmm5
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -288(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -296(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -304(%rbp)
    
    movsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .store_flux
    
.zero_flux:
    movsd $0.0, %xmm0
    movsd %xmm0, -280(%rbp)
    movsd %xmm0, -288(%rbp)
    movsd %xmm0, -296(%rbp)
    movsd %xmm0, -304(%rbp)
    movsd %xmm0, -312(%rbp)
    
.store_flux:
    mov -24(%rbp), %rax      # flux array
    mov %r10, %rcx
    imul $40, %rcx           # 5*8
    add %rcx, %rax
    
    movsd -280(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    
    inc %r10
    jmp .loop_faces
    
.end_function:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
