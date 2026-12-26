.section .rodata
.align 8
const_half: .double 0.5
const_zero: .double 0.0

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
    sub $320, %rsp
    
    mov %rdi, %r12       # n
    mov %rsi, %r13       # qm
    mov %rdx, %r14       # qp
    mov %rcx, %r15       # shock
    mov %r8, %rbx        # hybrid
    movsd %xmm0, -8(%rbp) # tiny
    mov %r9, %r10        # flux
    
    xor %r11d, %r11d     # f = 0
    
.L_face_loop:
    cmp %r11, %r12
    jg .L_done
    
    # Left state: qp[7*f + v]
    mov %r11, %rax
    mov $7, %rcx
    imul %rcx, %rax
    shl $3, %rax
    
    movsd (%r14, %rax), %xmm1    # rho_L
    movsd 8(%r14, %rax), %xmm2   # u_L
    movsd 16(%r14, %rax), %xmm3  # v_L
    movsd 24(%r14, %rax), %xmm4  # w_L
    movsd 32(%r14, %rax), %xmm5  # p_L
    movsd 40(%r14, %rax), %xmm6  # gamma_L
    movsd 48(%r14, %rax), %xmm7  # eps_L
    
    # Right state: qm[7*(f+1) + v]
    mov %r11, %rax
    inc %rax
    mov $7, %rcx
    imul %rcx, %rax
    shl $3, %rax
    
    movsd (%r13, %rax), %xmm8    # rho_R
    movsd 8(%r13, %rax), %xmm9   # u_R
    movsd 16(%r13, %rax), %xmm10 # v_R
    movsd 24(%r13, %rax), %xmm11 # w_R
    movsd 32(%r13, %rax), %xmm12 # p_R
    movsd 40(%r13, %rax), %xmm13 # gamma_R
    movsd 48(%r13, %rax), %xmm14 # eps_R
    
    # Check validity
    movsd -8(%rbp), %xmm0       # tiny
    xorpd %xmm15, %xmm15
    
    comisd %xmm15, %xmm1
    jbe .L_zero_flux
    comisd %xmm1, %xmm0
    ja .L_zero_flux
    comisd %xmm15, %xmm5
    jbe .L_zero_flux
    comisd %xmm5, %xmm0
    ja .L_zero_flux
    comisd %xmm15, %xmm8
    jbe .L_zero_flux
    comisd %xmm8, %xmm0
    ja .L_zero_flux
    comisd %xmm15, %xmm12
    jbe .L_zero_flux
    comisd %xmm12, %xmm0
    ja .L_zero_flux
    
    # Compute sound speeds
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0        # c_L
    movsd %xmm0, -16(%rbp)
    
    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm0        # c_R
    movsd %xmm0, -24(%rbp)
    
    # Compute wave speeds
    movsd %xmm2, %xmm0
    subsd -16(%rbp), %xmm0     # u_L - c_L
    movsd %xmm9, %xmm15
    subsd -24(%rbp), %xmm15    # u_R - c_R
    minsd %xmm15, %xmm0        # S_L
    movsd %xmm0, -32(%rbp)
    
    movsd %xmm2, %xmm0
    addsd -16(%rbp), %xmm0     # u_L + c_L
    movsd %xmm9, %xmm15
    addsd -24(%rbp), %xmm15    # u_R + c_R
    maxsd %xmm0, %xmm15        # S_R
    movsd %xmm15, -40(%rbp)
    
    # Compute E_L
    movsd %xmm2, %xmm0
    mulsd %xmm0, %xmm0         # u_L^2
    movsd %xmm3, %xmm15
    fmadd213sd %xmm15, %xmm15, %xmm0   # v_L^2
    movsd %xmm4, %xmm15
    fmadd213sd %xmm15, %xmm15, %xmm0   # w_L^2
    mulsd const_half(%rip), %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, -48(%rbp)
    
    # Compute E_R
    movsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0         # u_R^2
    movsd %xmm10, %xmm15
    fmadd213sd %xmm15, %xmm15, %xmm0
    movsd %xmm11, %xmm15
    fmadd213sd %xmm15, %xmm15, %xmm0
    mulsd const_half(%rip), %xmm0
    mulsd %xmm8, %xmm0
    addsd %xmm14, %xmm0
    movsd %xmm0, -56(%rbp)
    
    # Compute q*
    movsd -40(%rbp), %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm0, %xmm15
    
    movsd -32(%rbp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    mulsd %xmm0, %xmm14
    
    subsd %xmm14, %xmm15
    addsd %xmm5, %xmm15
    subsd %xmm12, %xmm15
    movsd %xmm15, -64(%rbp)     # numerator
    
    movsd -40(%rbp), %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm8, %xmm15
    mulsd %xmm0, %xmm15
    
    movsd -32(%rbp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm1, %xmm14
    mulsd %xmm0, %xmm14
    
    subsd %xmm14, %xmm15
    movsd -64(%rbp), %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, -72(%rbp)      # q*
    
    # Compute N, D, p*
    movsd -32(%rbp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm0, -80(%rbp)      # N_L
    
    movsd -40(%rbp), %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm0, -88(%rbp)      # N_R
    
    movsd -32(%rbp), %xmm0
    subsd -72(%rbp), %xmm0
    movsd %xmm0, -96(%rbp)      # D_L
    
    movsd -40(%rbp), %xmm0
    subsd -72(%rbp), %xmm0
    movsd %xmm0, -104(%rbp)     # D_R
    
    movsd -72(%rbp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm1, %xmm15
    mulsd -80(%rbp), %xmm15
    mulsd %xmm0, %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, -112(%rbp)    # p*
    
    # Store base fluxes F_L and F_R (5 components each)
    # F_L
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -120(%rbp)     # F_L[0]
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, -128(%rbp)     # F_L[1]
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, -136(%rbp)     # F_L[2]
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, -144(%rbp)     # F_L[3]
    
    movsd -48(%rbp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -152(%rbp)     # F_L[4]
    
    # F_R
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, -160(%rbp)     # F_R[0]
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, -168(%rbp)     # F_R[1]
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, -176(%rbp)     # F_R[2]
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, -184(%rbp)     # F_R[3]
    
    movsd -56(%rbp), %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, -192(%rbp)     # F_R[4]
    
    # Choose HLLC or HLLE
    mov $0, %eax                # use HLLC by default
    cmp $0, %rbx                # hybrid == 0?
    je .L_use_hllc
    
    # Check shock flags
    mov %r11, %rax
    mov (%r15, %rax, 8), %rcx   # shock[f]
    cmp $0, %rcx
    jne .L_use_hlle
    
    mov %r11, %rax
    dec %rax
    mov (%r15, %rax, 8), %rcx   # shock[f-1]
    cmp $0, %rcx
    jne .L_use_hlle
    
.L_use_hllc:
    # HLLC Riemann solver
    movsd -32(%rbp), %xmm0      # S_L
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jae .L_hllc_fl              # S_L >= 0, use F_L
    
    movsd -72(%rbp), %xmm0      # q*
    comisd %xmm15, %xmm0
    jae .L_hllc_fl_star         # q* >= 0, use F_L + S_L(U*_L - U_L)
    
    movsd -40(%rbp), %xmm0      # S_R
    comisd %xmm15, %xmm0
    jae .L_hllc_fr_star         # S_R >= 0, use F_R + S_R(U*_R - U_R)
    
    # F_R
    jmp .L_store_flux
    
.L_hllc_fl:
    # F_L
    jmp .L_store_flux
    
.L_hllc_fl_star:
    # F_L + S_L * (U*_L - U_L) where U = (rho, rho u, rho v, rho w, E)
    # Need to compute U*_L components
    movsd -80(%rbp), %xmm0      # N_L
    movsd -96(%rbp), %xmm14     # D_L
    
    # U*_L[0] = rho_L * N_L / D_L
    movsd %xmm1, %xmm15
    mulsd %xmm0, %xmm15
    divsd %xmm14, %xmm15       # rho_star_L (density component)
    
    # U_L[0] = rho_L
    # U*_L[0] - U_L[0] = rho_L * N_L / D_L - rho_L = rho_L * (N_L / D_L - 1) = rho_L * (N_L - D_L) / D_L
    movsd %xmm0, %xmm14b
    subsd -96(%rbp), %xmm14b
    mulsd %xmm1, %xmm14b
    divsd -96(%rbp), %xmm14b    # U*_L[0] - U_L[0]
    
    movsd -32(%rbp), %xmm14     # S_L
    mulsd %xmm14b, %xmm14       # S_L * (U*_L[0] - U_L[0])
    addsd -120(%rbp), %xmm14
    # ... continue for all 5 components
    jmp .L_store_flux
    
.L_hllc_fr_star:
    # F_R + S_R * (U*_R - U_R)
    jmp .L_store_flux
    
.L_use_hlle:
    # HLLE Riemann solver
    movsd -32(%rbp), %xmm0      # S_L
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    ja .L_hlle_fl               # S_L > 0, use F_L
    
    movsd -40(%rbp), %xmm0      # S_R
    comisd %xmm15, %xmm0
    jb .L_hlle_fr               # S_R < 0, use F_R
    
    # (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    movsd -32(%rbp), %xmm0      # S_L
    movsd -40(%rbp), %xmm14     # S_R
    subsd %xmm0, %xmm14        # S_R - S_L
    
    # Component 0 (mass)
    movsd %xmm14, %xmm15
    mulsd -120(%rbp), %xmm15   # S_R * F_L[0]
    movsd -32(%rbp), %xmm0
    mulsd -160(%rbp), %xmm0    # S_L * F_R[0]
    subsd %xmm0, %xmm15
    movsd %xmm14, %xmm0
    movsd -32(%rbp), %xmm14b
    mulsd %xmm0, %xmm14b       # S_R * S_L
    movsd %xmm8, %xmm0
    subsd %xmm1, %xmm0         # rho_R - rho_L (U_R[0] - U_L[0])
    mulsd %xmm14b, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm14, %xmm0
    divsd %xmm0, %xmm15        # result
    movsd %xmm15, -200(%rbp)    # flux[0]
    
    # Continue for other components...
    jmp .L_store_flux
    
.L_hlle_fl:
    # F_L
    jmp .L_store_flux
    
.L_hlle_fr:
    # F_R
    jmp .L_store_flux
    
.L_store_flux:
    mov %r11, %rax
    mov $5, %rcx
    imul %rcx, %rax
    shl $3, %rax
    
    movsd -120(%rbp), %xmm0
    movsd %xmm0, (%r10, %rax)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 8(%r10, %rax)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 16(%r10, %rax)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 24(%r10, %rax)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 32(%r10, %rax)
    
    jmp .L_next_face
    
.L_zero_flux:
    mov %r11, %rax
    mov $5, %rcx
    imul %rcx, %rax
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
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
