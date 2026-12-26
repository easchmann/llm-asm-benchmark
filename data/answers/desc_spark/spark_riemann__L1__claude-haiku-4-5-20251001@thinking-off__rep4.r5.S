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
    
    # Allocate local space
    sub $1024, %rsp
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # tiny on stack
    mov 16(%rbp), %r10       # r10 = flux
    
    xor %r11, %r11           # r11 = f (face counter)
    
.face_loop:
    cmp %r12, %r11
    jg .done
    
    # Load left state from qp[7*f]
    mov %r11, %rax
    imul $56, %rax           # 7*8 bytes per cell
    movsd (%r14, %rax), %xmm1
    movsd 8(%r14, %rax), %xmm2
    movsd 16(%r14, %rax), %xmm3
    movsd 24(%r14, %rax), %xmm4
    movsd 32(%r14, %rax), %xmm5
    movsd 40(%r14, %rax), %xmm6
    movsd 48(%r14, %rax), %xmm7
    
    movsd %xmm1, -16(%rbp)   # rho_L
    movsd %xmm2, -24(%rbp)   # u_L
    movsd %xmm3, -32(%rbp)   # v_L
    movsd %xmm4, -40(%rbp)   # w_L
    movsd %xmm5, -48(%rbp)   # p_L
    movsd %xmm6, -56(%rbp)   # gamma_L
    movsd %xmm7, -64(%rbp)   # re_L
    
    # Load right state from qm[7*(f+1)]
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm1
    movsd 8(%r13, %rax), %xmm2
    movsd 16(%r13, %rax), %xmm3
    movsd 24(%r13, %rax), %xmm4
    movsd 32(%r13, %rax), %xmm5
    movsd 40(%r13, %rax), %xmm6
    movsd 48(%r13, %rax), %xmm7
    
    movsd %xmm1, -72(%rbp)   # rho_R
    movsd %xmm2, -80(%rbp)   # u_R
    movsd %xmm3, -88(%rbp)   # v_R
    movsd %xmm4, -96(%rbp)   # w_R
    movsd %xmm5, -104(%rbp)  # p_R
    movsd %xmm6, -112(%rbp)  # gamma_R
    movsd %xmm7, -120(%rbp)  # re_R
    
    # Check tiny conditions
    movsd -8(%rbp), %xmm0    # tiny
    xorpd %xmm8, %xmm8       # 0.0
    
    # Check rho_L: 0 < rho_L < tiny?
    movsd -16(%rbp), %xmm1
    cmpltsd %xmm8, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .check_rho_r
    movsd -16(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
.check_rho_r:
    movsd -72(%rbp), %xmm1
    cmpltsd %xmm8, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .check_p_l
    movsd -72(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
.check_p_l:
    movsd -48(%rbp), %xmm1
    cmpltsd %xmm8, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .check_p_r
    movsd -48(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
.check_p_r:
    movsd -104(%rbp), %xmm1
    cmpltsd %xmm8, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .compute_speeds
    movsd -104(%rbp), %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jnz .write_zero_flux
    
.compute_speeds:
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd -56(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -16(%rbp), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -128(%rbp)
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd -112(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -136(%rbp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -24(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    movsd -136(%rbp), %xmm3
    subsd %xmm3, %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, -144(%rbp)
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -24(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    movsd -136(%rbp), %xmm3
    addsd %xmm3, %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, -152(%rbp)
    
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd .LC0(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -160(%rbp)
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd .LC0(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd -120(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -168(%rbp)
    
    # U_L
    movsd -16(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)
    
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)
    
    # U_R
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -232(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -240(%rbp)
    
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    
    # F_L
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -264(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)
    
    movsd -160(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)
    
    # F_R
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)
    
    movsd -168(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)
    
    # Check for shock
    mov %r11, %rax
    mov (%r15, %rax, 8), %rcx
    mov %r11, %rax
    add $1, %rax
    mov (%r15, %rax, 8), %rax
    or %rcx, %rax
    
    cmp $0, %rbx
    je .hllc_branch
    cmp $0, %rax
    je .hllc_branch
    
    # === HLLE SOLVER ===
    movsd -144(%rbp), %xmm5
    xorpd %xmm0, %xmm0
    cmpltsd %xmm0, %xmm5
    movmskpd %xmm5, %eax
    test %eax, %eax
    jz .hlle_test_sr
    
    # SL >= 0: F = F_L
    movsd -256(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    movsd -280(%rbp), %xmm3
    movsd -288(%rbp), %xmm4
    jmp .write_flux
    
.hlle_test_sr:
    movsd -152(%rbp), %xmm5
    xorpd %xmm0, %xmm0
    cmpltsd %xmm0, %xmm5
    movmskpd %xmm5, %eax
    test %eax, %eax
    jnz .hlle_middle
    
    # SR <= 0: F = F_R
    movsd -296(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    movsd -312(%rbp), %xmm2
    movsd -320(%rbp), %xmm3
    movsd -328(%rbp), %xmm4
    jmp .write_flux
    
.hlle_middle:
    # HLLE formula: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd -144(%rbp), %xmm5
    movsd -152(%rbp), %xmm6
    
    # Component 0
    movsd -256(%rbp), %xmm0
    movsd -296(%rbp), %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm6, %xmm3
    mulsd %xmm5, %xmm3
    movsd -216(%rbp), %xmm7
    movsd -176(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm2
    movsd %xmm6, %xmm7
    subsd %xmm5, %xmm7
    divsd %xmm7, %xmm2
    movsd %xmm2, %xmm0
    
    # Component 1
    movsd -264(%rbp), %xmm1
    movsd -304(%rbp), %xmm2
    movsd %xmm6, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm5, %xmm4
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm5, %xmm4
    movsd -224(%rbp), %xmm7
    movsd -184(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm3
    movsd %xmm6, %xmm7
    subsd %xmm5, %xmm7
    divsd %xmm7, %xmm3
    movsd %xmm3, %xmm1
    
    # Component 2
    movsd -272(%rbp), %xmm2
    movsd -312(%rbp), %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm4
    movsd %xmm6, %xmm7
    mulsd %xmm5, %xmm7
    movsd -232(%rbp), %xmm8
    movsd -192(%rbp), %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm4
    movsd %xmm6, %xmm8
    subsd %xmm5, %xmm8
    divsd %xmm8, %xmm4
    movsd %xmm4, %xmm2
    
    # Component 3
    movsd -280(%rbp), %xmm3
    movsd -320(%rbp), %xmm4
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm4, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm5, %xmm8
    movsd -240(%rbp), %xmm9
    movsd -200(%rbp), %xmm10
    subsd %xmm10, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm6, %xmm9
    subsd %xmm5, %xmm9
    divsd %xmm9, %xmm7
    movsd %xmm7, %xmm3
    
    # Component 4
    movsd -288(%rbp), %xmm4
    movsd -328(%rbp), %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm4, %xmm8
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm6, %xmm9
    mulsd %xmm5, %xmm9
    movsd -248(%rbp), %xmm10
    movsd -208(%rbp), %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm6, %xmm10
    subsd %xmm5, %xmm10
    divsd %xmm10, %xmm8
    movsd %xmm8, %xmm4
    
    jmp .write_flux
    
.hllc_branch:
    # === HLLC SOLVER ===
    movsd -144(%rbp), %xmm5
    xorpd %xmm0, %xmm0
    cmpltsd %xmm0, %xmm5
    movmskpd %xmm5, %eax
    test %eax, %eax
    jz .hllc_compute
    
    # SL >= 0: F = F_L
    movsd -256(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    movsd -280(%rbp), %xmm3
    movsd -288(%rbp), %xmm4
    jmp .write_flux
    
.hllc_compute:
    # Compute qs
    movsd -144(%rbp), %xmm5
    movsd -152(%rbp), %xmm6
    movsd -80(%rbp), %xmm7
    movsd -24(%rbp), %xmm8
    
    # qs numerator
    movsd %xmm6, %xmm0
    subsd %xmm7, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm5, %xmm1
    subsd %xmm8, %xmm1
    movsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm8, %xmm2
    mulsd %xmm2, %xmm1
    
    subsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # qs denominator
    movsd %xmm6, %xmm1
    subsd %xmm7, %xmm1
    movsd -72(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm5, %xmm2
    subsd %xmm8, %xmm2
    movsd -16(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)  # qs
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd %xmm5, %xmm1
    subsd %xmm8, %xmm1
    movsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm8, %xmm2
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -344(%rbp)  # ps
    
    # Check qs sign
    movsd -336(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movmskpd %xmm0, %eax
    test %eax, %eax
    jz .hllc_check_sr_2
    
    # qs >= 0: use left state
    xor %rcx, %rcx           # rcx = 0 for left state
    jmp .hllc_prepare_us
    
.hllc_check_sr_2:
    movsd -152(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movmskpd %xmm0, %eax
    test %eax, %eax
    jz .hllc_sr_neg_2
    
    # SR >= 0: use right state
    mov $1, %rcx             # rcx = 1 for right state
    jmp .hllc_prepare_us
    
.hllc_sr_neg_2:
    # SR < 0: F = F_R
    movsd -296(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    movsd -312(%rbp), %xmm2
    movsd -320(%rbp), %xmm3
    movsd -328(%rbp), %xmm4
    jmp .write_flux
    
.hllc_prepare_us:
    # rcx = 0 for left, 1 for right
    # Choose state based on rcx
    cmp $0, %rcx
    jne .hllc_use_right
    
    # Use left state
    movsd -16(%rbp), %xmm5
    movsd -24(%rbp), %xmm6
    movsd -32(%rbp), %xmm7
    movsd -40(%rbp), %xmm8
    movsd -48(%rbp), %xmm9
    movsd -160(%rbp), %xmm10
    movsd -256(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    movsd -280(%rbp), %xmm3
    movsd -288(%rbp), %xmm4
    movsd -144(%rbp), %xmm11
    jmp .hllc_compute_us
    
.hllc_use_right:
    # Use right state
    movsd -72(%rbp), %xmm5
    movsd -80(%rbp), %xmm6
    movsd -88(%rbp), %xmm7
    movsd -96(%rbp), %xmm8
    movsd -104(%rbp), %xmm9
    movsd -168(%rbp), %xmm10
    movsd -296(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    movsd -312(%rbp), %xmm2
    movsd -320(%rbp), %xmm3
    movsd -328(%rbp), %xmm4
    movsd -152(%rbp), %xmm11
    
.hllc_compute_us:
    # Registers:
    # xmm0-4: F_K
    # xmm5: rho_K, xmm6: u_K, xmm7: v_K, xmm8: w_K, xmm9: p_K, xmm10: E_K
    # xmm11: S
    # -336: qs, -344: ps
    
    # d = S - u_K
    movsd %xmm11, %xmm12
    subsd %xmm6, %xmm12
    
    # Us[0] = rho_K
    movsd %xmm5, -360(%rbp)
    
    # Us[1] = rho_K * qs
    movsd %xmm5, %xmm13
    movsd -336(%rbp), %xmm14
    mulsd %xmm14, %xmm13
    movsd %xmm13, -368(%rbp)
    
    # Us[2] = rho_K * v_K
    movsd %xmm5, %xmm13
    mulsd %xmm7, %xmm13
    movsd %xmm13, -376(%rbp)
    
    # Us[3] = rho_K * w_K
    movsd %xmm5, %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm13, -384(%rbp)
    
    # Us[4] = E_K * (S - u_K) / d + (ps*qs - p_K*u_K) / d
    movsd %xmm10, %xmm13
    movsd %xmm12, %xmm14
    mulsd %xmm14, %xmm13
    movsd -344(%rbp), %xmm14
    movsd -336(%rbp), %xmm15
    mulsd %xmm15, %xmm14
    movsd %xmm9, %xmm15
    movsd %xmm6, %xmm2
    mulsd %xmm2, %xmm15
    subsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    divsd %xmm12, %xmm13
    movsd %xmm13, -392(%rbp)
    
    # F = F_K + S * (Us - U_K)
    # Component 0: F[0] = F_K[0] + S * (Us[0] - U_K[0])
    movsd -360(%rbp), %xmm13
    cmp $0, %rcx
    jne .hllc_use_right_comp0
    # Left state
    movsd -176(%rbp), %xmm14
    jmp .hllc_comp0_compute
.hllc_use_right_comp0:
    # Right state
    movsd -216(%rbp), %xmm14
.hllc_comp0_compute:
    subsd %xmm14, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm0
    
    # Component 1
    movsd -368(%rbp), %xmm13
    cmp $0, %rcx
    jne .hllc_use_right_comp1
    # Left state
    movsd -184(%rbp), %xmm14
    jmp .hllc_comp1_compute
.hllc_use_right_comp1:
    # Right state
    movsd -224(%rbp), %xmm14
.hllc_comp1_compute:
    subsd %xmm14, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm1
    
    # Component 2
    movsd -376(%rbp), %xmm13
    cmp $0, %rcx
    jne .hllc_use_right_comp2
    # Left state
    movsd -192(%rbp), %xmm14
    jmp .hllc_comp2_compute
.hllc_use_right_comp2:
    # Right state
    movsd -232(%rbp), %xmm14
.hllc_comp2_compute:
    subsd %xmm14, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm2
    
    # Component 3
    movsd -384(%rbp), %xmm13
    cmp $0, %rcx
    jne .hllc_use_right_comp3
    # Left state
    movsd -200(%rbp), %xmm14
    jmp .hllc_comp3_compute
.hllc_use_right_comp3:
    # Right state
    movsd -240(%rbp), %xmm14
.hllc_comp3_compute:
    subsd %xmm14, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm3
    
    # Component 4
    movsd -392(%rbp), %xmm13
    cmp $0, %rcx
    jne .hllc_use_right_comp4
    # Left state
    movsd -208(%rbp), %xmm14
    jmp .hllc_comp4_compute
.hllc_use_right_comp4:
    # Right state
    movsd -248(%rbp), %xmm14
.hllc_comp4_compute:
    subsd %xmm14, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm4
    
.write_flux:
    mov %r11, %rax
    imul $40, %rax
    mov %r10, %rcx
    
    movsd %xmm0, (%rcx, %rax)
    movsd %xmm1, 8(%rcx, %rax)
    movsd %xmm2, 16(%rcx, %rax)
    movsd %xmm3, 24(%rcx, %rax)
    movsd %xmm4, 32(%rcx, %rax)
    
    inc %r11
    jmp .face_loop
    
.write_zero_flux:
    mov %r11, %rax
    imul $40, %rax
    mov %r10, %rcx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx, %rax)
    movsd %xmm0, 8(%rcx, %rax)
    movsd %xmm0, 16(%rcx, %rax)
    movsd %xmm0, 24(%rcx, %rax)
    movsd %xmm0, 32(%rcx, %rax)
    
    inc %r11
    jmp .face_loop
    
.done:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC0:
    .double 0.5
