.section .rodata
.align 8
const_half: .double 0.5

.globl spark_riemann
.text

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $512, %rsp
    
    mov %rdi, %r12       # n
    mov %rsi, %r13       # qm
    mov %rdx, %r14       # qp
    mov %rcx, %r15       # shock
    movsd %xmm0, -8(%rbp) # tiny
    mov %r9, %r10        # flux
    
    xor %r11d, %r11d     # f = 0
    
.L_face_loop:
    cmp %r12, %r11
    jg .L_done
    
    # Load left state from qp[7*f+v]
    mov %r11, %rax
    imul $7, %rax
    shl $3, %rax
    
    movsd (%r14, %rax), %xmm0    # rho_L
    movsd 8(%r14, %rax), %xmm1   # u_L
    movsd 16(%r14, %rax), %xmm2  # v_L
    movsd 24(%r14, %rax), %xmm3  # w_L
    movsd 32(%r14, %rax), %xmm4  # p_L
    movsd 40(%r14, %rax), %xmm5  # gamma_L
    movsd 48(%r14, %rax), %xmm6  # eps_L
    
    # Load right state from qm[7*(f+1)+v]
    mov %r11, %rax
    add $1, %rax
    imul $7, %rax
    shl $3, %rax
    
    movsd (%r13, %rax), %xmm7    # rho_R
    movsd 8(%r13, %rax), %xmm8   # u_R
    movsd 16(%r13, %rax), %xmm9  # v_R
    movsd 24(%r13, %rax), %xmm10 # w_R
    movsd 32(%r13, %rax), %xmm11 # p_R
    movsd 40(%r13, %rax), %xmm12 # gamma_R
    movsd 48(%r13, %rax), %xmm13 # eps_R
    
    # Check validity
    movsd -8(%rbp), %xmm14      # tiny
    xorpd %xmm15, %xmm15
    
    comisd %xmm15, %xmm0
    jbe .L_zero_flux
    comisd %xmm0, %xmm14
    jbe .L_zero_flux
    
    comisd %xmm15, %xmm4
    jbe .L_zero_flux
    comisd %xmm4, %xmm14
    jbe .L_zero_flux
    
    comisd %xmm15, %xmm7
    jbe .L_zero_flux
    comisd %xmm7, %xmm14
    jbe .L_zero_flux
    
    comisd %xmm15, %xmm11
    jbe .L_zero_flux
    comisd %xmm11, %xmm14
    jbe .L_zero_flux
    
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, -16(%rbp)
    
    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -24(%rbp)
    
    # Compute S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm14
    subsd -16(%rbp), %xmm14
    movsd %xmm8, %xmm15
    subsd -24(%rbp), %xmm15
    minsd %xmm15, %xmm14
    movsd %xmm14, -32(%rbp)
    
    # Compute S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm14
    addsd -16(%rbp), %xmm14
    movsd %xmm8, %xmm15
    addsd -24(%rbp), %xmm15
    maxsd %xmm14, %xmm15
    movsd %xmm15, -40(%rbp)
    
    # Compute E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    mulsd const_half(%rip), %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm6, %xmm14
    movsd %xmm14, -48(%rbp)
    
    # Compute E_R = 0.5 * rho_R * |u_R|^2 + eps_R
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    mulsd const_half(%rip), %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -56(%rbp)
    
    # Save states for later use
    movsd %xmm0, -64(%rbp)   # rho_L
    movsd %xmm1, -72(%rbp)   # u_L
    movsd %xmm2, -80(%rbp)   # v_L
    movsd %xmm3, -88(%rbp)   # w_L
    movsd %xmm4, -96(%rbp)   # p_L
    movsd %xmm6, -104(%rbp)  # eps_L
    movsd %xmm7, -112(%rbp)  # rho_R
    movsd %xmm8, -120(%rbp)  # u_R
    movsd %xmm9, -128(%rbp)  # v_R
    movsd %xmm10, -136(%rbp) # w_R
    movsd %xmm11, -144(%rbp) # p_R
    movsd %xmm13, -152(%rbp) # eps_R
    
    # Compute q*
    movsd -40(%rbp), %xmm14
    subsd %xmm8, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm14, %xmm15
    movsd %xmm15, -160(%rbp)
    
    movsd -32(%rbp), %xmm14
    subsd %xmm1, %xmm14
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm14, %xmm15
    movsd %xmm15, -168(%rbp)
    
    movsd -160(%rbp), %xmm14
    subsd -168(%rbp), %xmm14
    addsd %xmm4, %xmm14
    subsd %xmm11, %xmm14
    movsd %xmm14, -176(%rbp)
    
    movsd -40(%rbp), %xmm14
    subsd %xmm8, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm14, %xmm15
    
    movsd -32(%rbp), %xmm14
    subsd %xmm1, %xmm14
    movsd %xmm0, %xmm12
    mulsd %xmm14, %xmm12
    
    subsd %xmm12, %xmm15
    movsd -176(%rbp), %xmm14
    divsd %xmm15, %xmm14
    movsd %xmm14, -184(%rbp)
    
    # Compute N_L, N_R, D_L, D_R
    movsd -32(%rbp), %xmm14
    subsd %xmm1, %xmm14
    movsd %xmm14, -192(%rbp)
    
    movsd -40(%rbp), %xmm14
    subsd %xmm8, %xmm14
    movsd %xmm14, -200(%rbp)
    
    movsd -32(%rbp), %xmm14
    subsd -184(%rbp), %xmm14
    movsd %xmm14, -208(%rbp)
    
    movsd -40(%rbp), %xmm14
    subsd -184(%rbp), %xmm14
    movsd %xmm14, -216(%rbp)
    
    # Compute p* = rho_L N_L (q* - u_L) + p_L
    movsd %xmm0, %xmm14
    mulsd -192(%rbp), %xmm14
    movsd -184(%rbp), %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, -224(%rbp)
    
    # Store base fluxes F_L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -232(%rbp)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, -240(%rbp)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, -248(%rbp)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, -256(%rbp)
    
    movsd -48(%rbp), %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -264(%rbp)
    
    # Store base fluxes F_R
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -272(%rbp)
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm14, -280(%rbp)
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -288(%rbp)
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -296(%rbp)
    
    movsd -56(%rbp), %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -304(%rbp)
    
    # Decide HLLC or HLLE
    cmp $0, %r8              # Check if hybrid == 0
    je .L_use_hllc
    
    # Check shock flag: shock[f] (cell f-1) or shock[f+1] (cell f)
    mov %r11, %rcx
    mov (%r15, %rcx, 8), %rax
    cmp $0, %rax
    jne .L_use_hlle
    
    mov %r11, %rcx
    add $1, %rcx
    mov (%r15, %rcx, 8), %rax
    cmp $0, %rax
    jne .L_use_hlle
    
.L_use_hllc:
    xorpd %xmm14, %xmm14
    movsd -32(%rbp), %xmm15
    comisd %xmm14, %xmm15
    jae .L_hllc_fl
    
    movsd -184(%rbp), %xmm15
    comisd %xmm14, %xmm15
    jae .L_hllc_fl_star
    
    movsd -40(%rbp), %xmm15
    comisd %xmm14, %xmm15
    jae .L_hllc_fr_star
    
    jmp .L_flux_fr
    
.L_hllc_fl:
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    jmp .L_store_computed_flux
    
.L_hllc_fl_star:
    # flux[0] = F_L[0] + S_L * (U*_L[0] - U_L[0])
    movsd %xmm0, %xmm14
    mulsd -192(%rbp), %xmm14
    movsd -208(%rbp), %xmm12
    divsd %xmm12, %xmm14
    subsd %xmm0, %xmm14
    movsd -32(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    addsd -232(%rbp), %xmm14
    movsd %xmm14, -312(%rbp)
    
    # flux[1] = F_L[1] + S_L * (U*_L[1] - U_L[1])
    # U*_L[1] - U_L[1] = (rho_L N_L / D_L) * q* - rho_L * u_L
    movsd %xmm0, %xmm14
    movsd -192(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    movsd -184(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    movsd -208(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    subsd %xmm12, %xmm14
    movsd -32(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    addsd -240(%rbp), %xmm14
    movsd %xmm14, -320(%rbp)
    
    # flux[2] = F_L[2] + S_L * (U*_L[2] - U_L[2])
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    mulsd -192(%rbp), %xmm14
    movsd -208(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd %xmm0, %xmm12
    mulsd %xmm2, %xmm12
    subsd %xmm12, %xmm14
    movsd -32(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    addsd -248(%rbp), %xmm14
    movsd %xmm14, -328(%rbp)
    
    # flux[3] = F_L[3] + S_L * (U*_L[3] - U_L[3])
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    mulsd -192(%rbp), %xmm14
    movsd -208(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    subsd %xmm12, %xmm14
    movsd -32(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    addsd -256(%rbp), %xmm14
    movsd %xmm14, -336(%rbp)
    
    # flux[4] = F_L[4] + S_L * (U*_L[4] - U_L[4])
    movsd -48(%rbp), %xmm14
    mulsd -192(%rbp), %xmm14
    movsd -224(%rbp), %xmm12
    movsd -184(%rbp), %xmm13
    movsd %xmm12, %xmm15
    mulsd %xmm13, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm4, %xmm15
    mulsd %xmm1, %xmm15
    subsd %xmm15, %xmm14
    movsd -208(%rbp), %xmm15
    divsd %xmm15, %xmm14
    subsd -48(%rbp), %xmm14
    movsd -32(%rbp), %xmm15
    mulsd %xmm15, %xmm14
    addsd -264(%rbp), %xmm14
    movsd %xmm14, -344(%rbp)
    
    jmp .L_store_computed_flux
    
.L_hllc_fr_star:
    # flux[0] = F_R[0] + S_R * (U*_R[0] - U_R[0])
    movsd %xmm7, %xmm14
    mulsd -200(%rbp), %xmm14
    movsd -216(%rbp), %xmm12
    divsd %xmm12, %xmm14
    subsd %xmm7, %xmm14
    movsd -40(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    addsd -272(%rbp), %xmm14
    movsd %xmm14, -312(%rbp)
    
    # flux[1] = F_R[1] + S_R * (U*_R[1] - U_R[1])
    movsd %xmm7, %xmm14
    movsd -200(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    movsd -184(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    movsd -216(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm14
    movsd -40(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    addsd -280(%rbp), %xmm14
    movsd %xmm14, -320(%rbp)
    
    # flux[2] = F_R[2] + S_R * (U*_R[2] - U_R[2])
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    mulsd -200(%rbp), %xmm14
    movsd -216(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    subsd %xmm12, %xmm14
    movsd -40(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    addsd -288(%rbp), %xmm14
    movsd %xmm14, -328(%rbp)
    
    # flux[3] = F_R[3] + S_R * (U*_R[3] - U_R[3])
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    mulsd -200(%rbp), %xmm14
    movsd -216(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    subsd %xmm12, %xmm14
    movsd -40(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    addsd -296(%rbp), %xmm14
    movsd %xmm14, -336(%rbp)
    
    # flux[4] = F_R[4] + S_R * (U*_R[4] - U_R[4])
    movsd -56(%rbp), %xmm14
    mulsd -200(%rbp), %xmm14
    movsd -224(%rbp), %xmm12
    movsd -184(%rbp), %xmm13
    movsd %xmm12, %xmm15
    mulsd %xmm13, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm11, %xmm15
    mulsd %xmm8, %xmm15
    subsd %xmm15, %xmm14
    movsd -216(%rbp), %xmm15
    divsd %xmm15, %xmm14
    subsd -56(%rbp), %xmm14
    movsd -40(%rbp), %xmm15
    mulsd %xmm15, %xmm14
    addsd -304(%rbp), %xmm14
    movsd %xmm14, -344(%rbp)
    
    jmp .L_store_computed_flux
    
.L_flux_fr:
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    jmp .L_store_computed_flux
    
.L_use_hlle:
    xorpd %xmm14, %xmm14
    movsd -32(%rbp), %xmm15
    comisd %xmm14, %xmm15
    ja .L_hllc_fl
    
    movsd -40(%rbp), %xmm15
    comisd %xmm14, %xmm15
    jb .L_flux_fr
    
    movsd -40(%rbp), %xmm14
    subsd -32(%rbp), %xmm14
    movsd %xmm14, -352(%rbp)
    
    movsd -40(%rbp), %xmm14
    mulsd -232(%rbp), %xmm14
    movsd -32(%rbp), %xmm15
    mulsd -272(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -40(%rbp), %xmm15
    mulsd -32(%rbp), %xmm15
    movsd %xmm7, %xmm12
    subsd %xmm0, %xmm12
    mulsd %xmm15, %xmm12
    addsd %xmm12, %xmm14
    divsd -352(%rbp), %xmm14
    movsd %xmm14, -312(%rbp)
    
    movsd -40(%rbp), %xmm14
    mulsd -240(%rbp), %xmm14
    movsd -32(%rbp), %xmm15
    mulsd -280(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -40(%rbp), %xmm15
    mulsd -32(%rbp), %xmm15
    movsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm15, %xmm12
    addsd %xmm12, %xmm14
    divsd -352(%rbp), %xmm14
    movsd %xmm14, -320(%rbp)
    
    movsd -40(%rbp), %xmm14
    mulsd -248(%rbp), %xmm14
    movsd -32(%rbp), %xmm15
    mulsd -288(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -40(%rbp), %xmm15
    mulsd -32(%rbp), %xmm15
    movsd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm2, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm15, %xmm12
    addsd %xmm12, %xmm14
    divsd -352(%rbp), %xmm14
    movsd %xmm14, -328(%rbp)
    
    movsd -40(%rbp), %xmm14
    mulsd -256(%rbp), %xmm14
    movsd -32(%rbp), %xmm15
    mulsd -296(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -40(%rbp), %xmm15
    mulsd -32(%rbp), %xmm15
    movsd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm3, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm15, %xmm12
    addsd %xmm12, %xmm14
    divsd -352(%rbp), %xmm14
    movsd %xmm14, -336(%rbp)
    
    movsd -40(%rbp), %xmm14
    mulsd -264(%rbp), %xmm14
    movsd -32(%rbp), %xmm15
    mulsd -304(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -40(%rbp), %xmm15
    mulsd -32(%rbp), %xmm15
    movsd -48(%rbp), %xmm12
    subsd -56(%rbp), %xmm12
    mulsd %xmm15, %xmm12
    addsd %xmm12, %xmm14
    divsd -352(%rbp), %xmm14
    movsd %xmm14, -344(%rbp)
    
.L_store_computed_flux:
    mov %r11, %rax
    imul $5, %rax
    shl $3, %rax
    
    movsd -312(%rbp), %xmm0
    movsd %xmm0, (%r10, %rax)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 8(%r10, %rax)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 16(%r10, %rax)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 24(%r10, %rax)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 32(%r10, %rax)
    
    jmp .L_next_face
    
.L_zero_flux:
    mov %r11, %rax
    imul $5, %rax
    shl $3, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10, %rax)
    movsd %xmm0, 8(%r10, %rax)
    movsd %xmm0, 16(%r10, %rax)
    movsd %xmm0, 24(%r10, %rax)
    movsd %xmm0, 32(%r10, %rax)
    
.L_next_face:
    inc %r11
    jmp .L_face_loop
    
.L_done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
