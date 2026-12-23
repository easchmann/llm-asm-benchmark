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
    mov %r9, -16(%rbp)       # flux on stack (from r9 arg)
    
    xor %r10, %r10           # r10 = f (face counter)
    
.loop_faces:
    cmp %r10, %r12
    jl .end_function
    
    # Get left state from qp[7*(f)] = qp[7*f]
    mov %r10, %rax
    imul $56, %rax           # 7*8*f
    add %r14, %rax           # rax points to left state in qp
    
    # Get right state from qm[7*(f+1)]
    mov %r10, %rdx
    add $1, %rdx
    imul $56, %rdx           # 7*8*(f+1)
    add %r13, %rdx           # rdx points to right state in qm
    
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
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .zero_flux
.not_tiny_l:
    movsd -88(%rbp), %xmm0
    comisd %xmm7, %xmm0
    ja .not_tiny_r
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .zero_flux
.not_tiny_r:
    
    movsd -64(%rbp), %xmm0
    comisd %xmm7, %xmm0
    ja .not_tiny_pl
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .zero_flux
.not_tiny_pl:
    movsd -120(%rbp), %xmm0
    comisd %xmm7, %xmm0
    ja .not_tiny_pr
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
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
    movsd -8(%rbp), %xmm5
    xorpd %xmm5, %xmm5       # clear xmm5
    movsd -8(%rbp), %xmm5
    xorpd %xmm6, %xmm6
    movsd -8(%rbp), %xmm7
    xorpd %xmm7, %xmm7
    mov $1, %eax
    cvtsi2sd %eax, %xmm5      # load 1.0
    mov $2, %eax
    cvtsi2sd %eax, %xmm6      # load 2.0
    divsd %xmm6, %xmm5        # 0.5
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
    mov $2, %eax
    cvtsi2sd %eax, %xmm5
    mov $1, %eax
    cvtsi2sd %eax, %xmm6
    divsd %xmm5, %xmm6
    mulsd %xmm6, %xmm4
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
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hlle_left_flux
    
    movsd -184(%rbp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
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
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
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
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_use_left
    
    movsd -184(%rbp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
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
    
    # Right physical flux components
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -96(%rbp), %xmm1   # u_R
    movsd -120(%rbp), %xmm2  # p_R
    movsd -104(%rbp), %xmm3  # v_R
    movsd -112(%rbp), %xmm4  # w_R
    movsd -168(%rbp), %xmm5  # E_R
    
    # flux_R[0] = rho_R * u_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    # flux_R[1] = rho_R*u_R*u_R + p_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -288(%rbp)
    
    # flux_R[2] = rho_R*u_R*v_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -296(%rbp)
    
    # flux_R[3] = rho_R*u_R*w_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -304(%rbp)
    
    # flux_R[4] = (E_R + p_R)*u_R
    movsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    # Now add S*(U_star - U_R) terms
    movsd -264(%rbp), %xmm0  # S
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -272(%rbp), %xmm2  # r
    mulsd %xmm2, %xmm1       # rho_R*r
    movsd -88(%rbp), %xmm3   # rho_R
    subsd %xmm3, %xmm1       # rho_R*r - rho_R = rho_R(r-1)
    mulsd %xmm0, %xmm1       # S*rho_R(r-1)
    movsd -280(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -280(%rbp)
    
    # For momentum, we need more complex terms with contact state
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -272(%rbp), %xmm1  # r
    mulsd %xmm1, %xmm0       # rho_R*r
    movsd -248(%rbp), %xmm1  # qs
    mulsd %xmm1, %xmm0       # rho_R*r*qs (U_star[1])
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -96(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1       # rho_R*u_R (U_R[1])
    subsd %xmm1, %xmm0       # U_star[1] - U_R[1]
    movsd -264(%rbp), %xmm1  # S
    mulsd %xmm1, %xmm0
    movsd -288(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -288(%rbp)
    
    # v momentum
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -272(%rbp), %xmm1  # r
    mulsd %xmm1, %xmm0       # rho_R*r
    movsd -104(%rbp), %xmm1  # v_R
    mulsd %xmm1, %xmm0       # rho_R*r*v_R (U_star[2])
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -104(%rbp), %xmm2  # v_R
    mulsd %xmm2, %xmm1       # rho_R*v_R (U_R[2])
    subsd %xmm1, %xmm0       # U_star[2] - U_R[2]
    movsd -264(%rbp), %xmm1  # S
    mulsd %xmm1, %xmm0
    movsd -296(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -296(%rbp)
    
    # w momentum
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -272(%rbp), %xmm1  # r
    mulsd %xmm1, %xmm0       # rho_R*r
    movsd -112(%rbp), %xmm1  # w_R
    mulsd %xmm1, %xmm0       # rho_R*r*w_R (U_star[3])
    
    movsd -88(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2  # w_R
    mulsd %xmm2, %xmm1       # rho_R*w_R (U_R[3])
    subsd %xmm1, %xmm0       # U_star[3] - U_R[3]
    movsd -264(%rbp), %xmm1  # S
    mulsd %xmm1, %xmm0
    movsd -304(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -304(%rbp)
    
    # Energy: E_star = E_R*r + (ps*qs - p_R*u_R)/(S - qs)
    movsd -168(%rbp), %xmm0  # E_R
    movsd -272(%rbp), %xmm1  # r
    mulsd %xmm1, %xmm0       # E_R*r
    
    movsd -256(%rbp), %xmm1  # ps
    movsd -248(%rbp), %xmm2  # qs
    mulsd %xmm2, %xmm1       # ps*qs
    movsd -120(%rbp), %xmm2  # p_R
    movsd -96(%rbp), %xmm3   # u_R
    mulsd %xmm3, %xmm2       # p_R*u_R
    subsd %xmm2, %xmm1       # ps*qs - p_R*u_R
    
    movsd -264(%rbp), %xmm2  # S
    movsd -248(%rbp), %xmm3  # qs
    subsd %xmm3, %xmm2       # S - qs
    divsd %xmm2, %xmm1       # (ps*qs - p_R*u_R)/(S - qs)
    
    addsd %xmm1, %xmm0       # E_R*r + ...
    
    # U_star[4] - U_R[4]
    movsd -168(%rbp), %xmm1  # E_R
    subsd %xmm1, %xmm0
    
    movsd -264(%rbp), %xmm1  # S
    mulsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp)
    
    jmp .store_flux
    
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
    movsd %xmm6, -280(%rbp)
    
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
    
    # Add S*(U_star - U_L) terms
    movsd -264(%rbp), %xmm0  # S
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -272(%rbp), %xmm2  # r
    mulsd %xmm2, %xmm1       # rho_L*r
    movsd -32(%rbp), %xmm3   # rho_L
    subsd %xmm3, %xmm1       # rho_L*r - rho_L = rho_L(r-1)
    mulsd %xmm0, %xmm1       # S*rho_L(r-1)
    movsd -280(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -280(%rbp)
    
    # x momentum: S*(rho_L*r*qs - rho_L*u_L)
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -272(%rbp), %xmm1  # r
    mulsd %xmm1, %xmm0       # rho_L*r
    movsd -248(%rbp), %xmm1  # qs
    mulsd %xmm1, %xmm0       # rho_L*r*qs (U_star[1])
    
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -40(%rbp), %xmm2   # u_L
    mulsd %xmm2, %xmm1       # rho_L*u_L (U_L[1])
    subsd %xmm1, %xmm0       # U_star[1] - U_L[1]
    movsd -264(%rbp), %xmm1  # S
    mulsd %xmm1, %xmm0
    movsd -288(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -288(%rbp)
    
    # v momentum
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -272(%rbp), %xmm1  # r
    mulsd %xmm1, %xmm0       # rho_L*r
    movsd -48(%rbp), %xmm1   # v_L
    mulsd %xmm1, %xmm0       # rho_L*r*v_L (U_star[2])
    
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -48(%rbp), %xmm2   # v_L
    mulsd %xmm2, %xmm1       # rho_L*v_L (U_L[2])
    subsd %xmm1, %xmm0       # U_star[2] - U_L[2]
    movsd -264(%rbp), %xmm1  # S
    mulsd %xmm1, %xmm0
    movsd -296(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -296(%rbp)
    
    # w momentum
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -272(%rbp), %xmm1  # r
    mulsd %xmm1, %xmm0       # rho_L*r
    movsd -56(%rbp), %xmm1   # w_L
    mulsd %xmm1, %xmm0       # rho_L*r*w_L (U_star[3])
    
    movsd -32(%rbp), %xmm1   # rho_L
    movsd -56(%rbp), %xmm2   # w_L
    mulsd %xmm2, %xmm1       # rho_L*w_L (U_L[3])
    subsd %xmm1, %xmm0       # U_star[3] - U_L[3]
    movsd -264(%rbp), %xmm1  # S
    mulsd %xmm1, %xmm0
    movsd -304(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -304(%rbp)
    
    # Energy
    movsd -160(%rbp), %xmm0  # E_L
    movsd -272(%rbp), %xmm1  # r
    mulsd %xmm1, %xmm0       # E_L*r
    
    movsd -256(%rbp), %xmm1  # ps
    movsd -248(%rbp), %xmm2  # qs
    mulsd %xmm2, %xmm1       # ps*qs
    movsd -64(%rbp), %xmm2   # p_L
    movsd -40(%rbp), %xmm3   # u_L
    mulsd %xmm3, %xmm2       # p_L*u_L
    subsd %xmm2, %xmm1       # ps*qs - p_L*u_L
    
    movsd -264(%rbp), %xmm2  # S
    movsd -248(%rbp), %xmm3  # qs
    subsd %xmm3, %xmm2       # S - qs
    divsd %xmm2, %xmm1
    
    addsd %xmm1, %xmm0       # E_L*r + (ps*qs - p_L*u_L)/(S-qs)
    
    # U_star[4] - U_L[4]
    movsd -160(%rbp), %xmm1  # E_L
    subsd %xmm1, %xmm0
    
    movsd -264(%rbp), %xmm1  # S
    mulsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp)
    
    jmp .store_flux
    
.hllc_left:
    # SL >= 0, use left physical flux
    movsd -32(%rbp), %xmm0   # rho_L
    movsd -40(%rbp), %xmm1   # u_L
    movsd -64(%rbp), %xmm2   # p_L
    movsd -48(%rbp), %xmm3   # v_L
    movsd -56(%rbp), %xmm4   # w_L
    movsd -160(%rbp), %xmm5  # E_L
    
    # flux[0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    # flux[1] = rho*u*u + p
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -288(%rbp)
    
    # flux[2] = rho*u*v
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -296(%rbp)
    
    # flux[3] = rho*u*w
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -304(%rbp)
    
    # flux[4] = (E+p)*u
    movsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .store_flux
    
.hllc_right:
    # SR < 0, use right physical flux
    movsd -88(%rbp), %xmm0   # rho_R
    movsd -96(%rbp), %xmm1   # u_R
    movsd -120(%rbp), %xmm2  # p_R
    movsd -104(%rbp), %xmm3  # v_R
    movsd -112(%rbp), %xmm4  # w_R
    movsd -168(%rbp), %xmm5  # E_R
    
    # flux[0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    # flux[1] = rho*u*u + p
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -288(%rbp)
    
    # flux[2] = rho*u*v
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -296(%rbp)
    
    # flux[3] = rho*u*w
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -304(%rbp)
    
    # flux[4] = (E+p)*u
    movsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .store_flux
    
.zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, -280(%rbp)
    movsd %xmm0, -288(%rbp)
    movsd %xmm0, -296(%rbp)
    movsd %xmm0, -304(%rbp)
    movsd %xmm0, -312(%rbp)
    
.store_flux:
    mov -16(%rbp), %rax      # flux array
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
