.section .rodata
.align 8
.L0.5: .double 0.5

.text
.globl spark_riemann

spark_riemann:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x300, %rsp
    
    mov %rdi, %r12      # n
    mov %rsi, %r13      # qm
    mov %rdx, %r14      # qp
    mov %rcx, %rbx      # shock
    mov %r8, %r10       # hybrid
    mov %r9, %r11       # flux
    movsd %xmm0, (%rsp) # tiny
    
    lea .L0.5(%rip), %rax
    movsd (%rax), %xmm15
    
    xor %r15d, %r15d
.Lface_loop:
    cmp %r12, %r15
    ja .Lface_loop_end
    
    mov %r15, %rax
    imul $56, %rax
    
    # Load left state (qp[7*f+v])
    movsd (%r14,%rax), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 8(%r14,%rax), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 16(%r14,%rax), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 24(%r14,%rax), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd 32(%r14,%rax), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 40(%r14,%rax), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd 48(%r14,%rax), %xmm0
    movsd %xmm0, 56(%rsp)
    
    # Load right state (qm[7*(f+1)+v])
    mov %r15, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 8(%r13,%rax), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd 16(%r13,%rax), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd 24(%r13,%rax), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd 32(%r13,%rax), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 40(%r13,%rax), %xmm0
    movsd %xmm0, 104(%rsp)
    movsd 48(%r13,%rax), %xmm0
    movsd %xmm0, 112(%rsp)
    
    # Check tiny constraints
    movsd (%rsp), %xmm7
    
    # Check rho_L
    movsd 8(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lcheck_rho_r
    movsd 8(%rsp), %xmm0
    cmpltsd %xmm7, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lzero_flux
.Lcheck_rho_r:
    movsd 64(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lcheck_p_l
    movsd 64(%rsp), %xmm0
    cmpltsd %xmm7, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lzero_flux
.Lcheck_p_l:
    movsd 40(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lcheck_p_r
    movsd 40(%rsp), %xmm0
    cmpltsd %xmm7, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lzero_flux
.Lcheck_p_r:
    movsd 96(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lcompute_cs
    movsd 96(%rsp), %xmm0
    cmpltsd %xmm7, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lzero_flux
    
.Lcompute_cs:
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd 48(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    divsd 8(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 104(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    divsd 64(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 128(%rsp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd 16(%rsp), %xmm0
    subsd 120(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    subsd 128(%rsp), %xmm1
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lsl_is_left
    movsd 72(%rsp), %xmm0
    subsd 128(%rsp), %xmm0
.Lsl_is_left:
    movsd %xmm0, 136(%rsp)
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd 16(%rsp), %xmm0
    addsd 120(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    addsd 128(%rsp), %xmm1
    cmpltsd %xmm0, %xmm1
    movq %xmm1, %rax
    test %rax, %rax
    jnz .Lsr_is_right
    movsd %xmm0, %xmm1
.Lsr_is_right:
    movsd %xmm1, 144(%rsp)
    
    # Compute E_L and E_R
    movsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 56(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)
    
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 112(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    
    # Compute F_L
    movsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    
    movsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    
    movsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    movsd 152(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    # Compute F_R
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    
    movsd 160(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    
    # Scheme selection
    cmp $0, %r10
    je .Lhllc_scheme
    
    # Check shock
    mov %r15, %rax
    mov (%rbx,%rax,8), %rcx
    mov %r15, %rax
    add $1, %rax
    mov (%rbx,%rax,8), %rdx
    or %rcx, %rdx
    je .Lhllc_scheme
    
    # HLLE scheme
    movsd 136(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0  # 0 < SL?
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lhlle_check_sr
    # SL > 0: use F_L
    mov %r15, %rax
    imul $40, %rax
    movsd 168(%rsp), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhlle_check_sr:
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1  # SR < 0?
    movq %xmm1, %rax
    test %rax, %rax
    jz .Lhlle_middle
    # SR < 0: use F_R
    mov %r15, %rax
    imul $40, %rax
    movsd 208(%rsp), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhlle_middle:
    movsd 144(%rsp), %xmm8
    movsd 136(%rsp), %xmm9
    subsd %xmm9, %xmm8
    
    mov %r15, %rax
    imul $40, %rax
    
    # Component 0
    movsd 168(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 208(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    subsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, (%r11,%rax)
    
    # Component 1
    movsd 176(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 216(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 8(%r11,%rax)
    
    # Component 2
    movsd 184(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 224(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 16(%r11,%rax)
    
    # Component 3
    movsd 192(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 232(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 32(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 24(%r11,%rax)
    
    # Component 4
    movsd 200(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 240(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 160(%rsp), %xmm2
    subsd 152(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_scheme:
    movsd 136(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0  # 0 < SL? (SL >= 0?)
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lhllc_middle
    # SL >= 0: use F_L
    mov %r15, %rax
    imul $40, %rax
    movsd 168(%rsp), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_middle:
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    # Numerator
    movsd 64(%rsp), %xmm0  # rho_R
    movsd 72(%rsp), %xmm1  # u_R
    mulsd %xmm1, %xmm0    # rho_R * u_R
    movsd 144(%rsp), %xmm1 # SR
    subsd 72(%rsp), %xmm1  # SR - u_R
    mulsd %xmm1, %xmm0    # rho_R * u_R * (SR - u_R)
    
    movsd 8(%rsp), %xmm1   # rho_L
    movsd 16(%rsp), %xmm2  # u_L
    mulsd %xmm2, %xmm1    # rho_L * u_L
    movsd 136(%rsp), %xmm2 # SL
    subsd 16(%rsp), %xmm2  # SL - u_L
    mulsd %xmm2, %xmm1    # rho_L * u_L * (SL - u_L)
    
    subsd %xmm1, %xmm0    # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
    movsd 40(%rsp), %xmm1  # p_L
    subsd 96(%rsp), %xmm1  # p_L - p_R
    addsd %xmm1, %xmm0    # numerator
    
    # Denominator
    movsd 64(%rsp), %xmm1  # rho_R
    movsd 144(%rsp), %xmm2 # SR
    subsd 72(%rsp), %xmm2  # SR - u_R
    mulsd %xmm2, %xmm1    # rho_R * (SR - u_R)
    movsd 8(%rsp), %xmm2   # rho_L
    movsd 136(%rsp), %xmm3 # SL
    subsd 16(%rsp), %xmm3  # SL - u_L
    mulsd %xmm3, %xmm2    # rho_L * (SL - u_L)
    subsd %xmm2, %xmm1    # denominator
    
    divsd %xmm1, %xmm0
    movsd %xmm0, 248(%rsp)  # qs
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd 8(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    subsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 248(%rsp), %xmm1
    subsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)  # ps
    
    movsd 248(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0  # 0 < qs?
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lhllc_use_l
    
    # qs <= 0, check SR
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0  # 0 < SR?
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lhllc_use_r
    # SR >= 0: use R state with F_R
    mov %r15, %rax
    imul $40, %rax
    movsd 208(%rsp), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_use_r:
    # SR < 0: use R state with SR
    movsd 144(%rsp), %xmm8  # S = SR
    movsd 64(%rsp), %xmm0   # rho_R
    movsd 144(%rsp), %xmm1  # SR
    subsd 72(%rsp), %xmm1   # SR - u_R
    movsd 248(%rsp), %xmm2  # qs
    subsd 72(%rsp), %xmm2   # qs - u_R
    
    movsd %xmm8, %xmm10
    subsd %xmm2, %xmm10     # d = SR - qs
    
    mov %r15, %rax
    imul $40, %rax
    
    # U_star[0] = rho_R * (SR - u_R) / d
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2     # rho_R * (SR - u_R)
    divsd %xmm10, %xmm2    # rho_R * (SR - u_R) / d
    # F[0] = F_R[0] + SR * (U_star[0] - rho_R)
    movsd 208(%rsp), %xmm3
    movsd %xmm2, %xmm4
    subsd 64(%rsp), %xmm4  # U_star[0] - rho_R
    mulsd %xmm8, %xmm4     # SR * (U_star[0] - rho_R)
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r11,%rax)
    
    # U_star[1] = rho_R * (SR - u_R) / d * qs
    movsd %xmm2, %xmm3
    movsd 248(%rsp), %xmm4
    mulsd %xmm4, %xmm3    # U_star[1]
    # F[1] = F_R[1] + SR * (U_star[1] - rho_R*u_R)
    movsd 216(%rsp), %xmm4
    movsd 64(%rsp), %xmm5
    movsd 72(%rsp), %xmm6
    mulsd %xmm6, %xmm5    # rho_R * u_R
    movsd %xmm3, %xmm6
    subsd %xmm5, %xmm6    # U_star[1] - rho_R*u_R
    mulsd %xmm8, %xmm6    # SR * (...)
    addsd %xmm6, %xmm4
    movsd %xmm4, 8(%r11,%rax)
    
    # Component 2: U_star[2] = rho_R * v_R * (SR - u_R) / d
    movsd 80(%rsp), %xmm3  # v_R
    movsd %xmm1, %xmm4     # SR - u_R
    mulsd %xmm3, %xmm4    # v_R * (SR - u_R)
    mulsd %xmm0, %xmm4    # rho_R * v_R * (SR - u_R)
    divsd %xmm10, %xmm4   # U_star[2]
    # F[2] = F_R[2] + SR * (U_star[2] - rho_R*v_R)
    movsd 224(%rsp), %xmm5
    movsd 64(%rsp), %xmm6
    movsd 80(%rsp), %xmm7
    mulsd %xmm7, %xmm6    # rho_R * v_R
    movsd %xmm4, %xmm7
    subsd %xmm6, %xmm7    # U_star[2] - rho_R*v_R
    mulsd %xmm8, %xmm7    # SR * (...)
    addsd %xmm7, %xmm5
    movsd %xmm5, 16(%r11,%rax)
    
    # Component 3: similar to component 2
    movsd 88(%rsp), %xmm3  # w_R
    movsd %xmm1, %xmm4     # SR - u_R
    mulsd %xmm3, %xmm4    # w_R * (SR - u_R)
    mulsd %xmm0, %xmm4    # rho_R * w_R * (SR - u_R)
    divsd %xmm10, %xmm4   # U_star[3]
    # F[3] = F_R[3] + SR * (U_star[3] - rho_R*w_R)
    movsd 232(%rsp), %xmm5
    movsd 64(%rsp), %xmm6
    movsd 88(%rsp), %xmm7
    mulsd %xmm7, %xmm6    # rho_R * w_R
    movsd %xmm4, %xmm7
    subsd %xmm6, %xmm7    # U_star[3] - rho_R*w_R
    mulsd %xmm8, %xmm7    # SR * (...)
    addsd %xmm7, %xmm5
    movsd %xmm5, 24(%r11,%rax)
    
    # Component 4: E_K * (S - u_K) / d + (ps*qs - p_K*u_K) / d
    movsd 160(%rsp), %xmm2 # E_R
    movsd %xmm8, %xmm3     # SR
    subsd 72(%rsp), %xmm3  # SR - u_R
    mulsd %xmm2, %xmm3    # E_R * (SR - u_R)
    divsd %xmm10, %xmm3   # E_R * (SR - u_R) / d
    
    movsd 256(%rsp), %xmm4 # ps
    movsd 248(%rsp), %xmm5 # qs
    mulsd %xmm5, %xmm4    # ps * qs
    movsd 96(%rsp), %xmm5  # p_R
    movsd 72(%rsp), %xmm6  # u_R
    mulsd %xmm6, %xmm5    # p_R * u_R
    subsd %xmm5, %xmm4    # ps*qs - p_R*u_R
    divsd %xmm10, %xmm4   # (ps*qs - p_R*u_R) / d
    
    addsd %xmm4, %xmm3    # U_star[4]
    # F[4] = F_R[4] + SR * (U_star[4] - E_R)
    movsd 240(%rsp), %xmm4
    movsd %xmm3, %xmm5
    subsd 160(%rsp), %xmm5 # U_star[4] - E_R
    mulsd %xmm8, %xmm5     # SR * (...)
    addsd %xmm5, %xmm4
    movsd %xmm4, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_use_l:
    # qs > 0: use L state with SL
    movsd 136(%rsp), %xmm8  # S = SL
    movsd 8(%rsp), %xmm0    # rho_L
    movsd 136(%rsp), %xmm1  # SL
    subsd 16(%rsp), %xmm1   # SL - u_L
    movsd 248(%rsp), %xmm2  # qs
    subsd 16(%rsp), %xmm2   # qs - u_L
    
    movsd %xmm8, %xmm10
    subsd %xmm2, %xmm10     # d = SL - qs
    
    mov %r15, %rax
    imul $40, %rax
    
    # U_star[0] = rho_L * (SL - u_L) / d
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2     # rho_L * (SL - u_L)
    divsd %xmm10, %xmm2    # rho_L * (SL - u_L) / d
    # F[0] = F_L[0] + SL * (U_star[0] - rho_L)
    movsd 168(%rsp), %xmm3
    movsd %xmm2, %xmm4
    subsd 8(%rsp), %xmm4   # U_star[0] - rho_L
    mulsd %xmm8, %xmm4     # SL * (U_star[0] - rho_L)
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r11,%rax)
    
    # U_star[1] = rho_L * (SL - u_L) / d * qs
    movsd %xmm2, %xmm3
    movsd 248(%rsp), %xmm4
    mulsd %xmm4, %xmm3    # U_star[1]
    # F[1] = F_L[1] + SL * (U_star[1] - rho_L*u_L)
    movsd 176(%rsp), %xmm4
    movsd 8(%rsp), %xmm5
    movsd 16(%rsp), %xmm6
    mulsd %xmm6, %xmm5    # rho_L * u_L
    movsd %xmm3, %xmm6
    subsd %xmm5, %xmm6    # U_star[1] - rho_L*u_L
    mulsd %xmm8, %xmm6    # SL * (...)
    addsd %xmm6, %xmm4
    movsd %xmm4, 8(%r11,%rax)
    
    # Component 2: U_star[2] = rho_L * v_L * (SL - u_L) / d
    movsd 24(%rsp), %xmm3  # v_L
    movsd %xmm1, %xmm4     # SL - u_L
    mulsd %xmm3, %xmm4    # v_L * (SL - u_L)
    mulsd %xmm0, %xmm4    # rho_L * v_L * (SL - u_L)
    divsd %xmm10, %xmm4   # U_star[2]
    # F[2] = F_L[2] + SL * (U_star[2] - rho_L*v_L)
    movsd 184(%rsp), %xmm5
    movsd 8(%rsp), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd %xmm7, %xmm6    # rho_L * v_L
    movsd %xmm4, %xmm7
    subsd %xmm6, %xmm7    # U_star[2] - rho_L*v_L
    mulsd %xmm8, %xmm7    # SL * (...)
    addsd %xmm7, %xmm5
    movsd %xmm5, 16(%r11,%rax)
    
    # Component 3: similar to component 2
    movsd 32(%rsp), %xmm3  # w_L
    movsd %xmm1, %xmm4     # SL - u_L
    mulsd %xmm3, %xmm4    # w_L * (SL - u_L)
    mulsd %xmm0, %xmm4    # rho_L * w_L * (SL - u_L)
    divsd %xmm10, %xmm4   # U_star[3]
    # F[3] = F_L[3] + SL * (U_star[3] - rho_L*w_L)
    movsd 192(%rsp), %xmm5
    movsd 8(%rsp), %xmm6
    movsd 32(%rsp), %xmm7
    mulsd %xmm7, %xmm6    # rho_L * w_L
    movsd %xmm4, %xmm7
    subsd %xmm6, %xmm7    # U_star[3] - rho_L*w_L
    mulsd %xmm8, %xmm7    # SL * (...)
    addsd %xmm7, %xmm5
    movsd %xmm5, 24(%r11,%rax)
    
    # Component 4
    movsd 152(%rsp), %xmm2 # E_L
    movsd %xmm8, %xmm3     # SL
    subsd 16(%rsp), %xmm3  # SL - u_L
    mulsd %xmm2, %xmm3    # E_L * (SL - u_L)
    divsd %xmm10, %xmm3   # E_L * (SL - u_L) / d
    
    movsd 256(%rsp), %xmm4 # ps
    movsd 248(%rsp), %xmm5 # qs
    mulsd %xmm5, %xmm4    # ps * qs
    movsd 40(%rsp), %xmm5  # p_L
    movsd 16(%rsp), %xmm6  # u_L
    mulsd %xmm6, %xmm5    # p_L * u_L
    subsd %xmm5, %xmm4    # ps*qs - p_L*u_L
    divsd %xmm10, %xmm4   # (ps*qs - p_L*u_L) / d
    
    addsd %xmm4, %xmm3    # U_star[4]
    # F[4] = F_L[4] + SL * (U_star[4] - E_L)
    movsd 200(%rsp), %xmm4
    movsd %xmm3, %xmm5
    subsd 152(%rsp), %xmm5 # U_star[4] - E_L
    mulsd %xmm8, %xmm5     # SL * (...)
    addsd %xmm5, %xmm4
    movsd %xmm4, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lzero_flux:
    xorpd %xmm0, %xmm0
    mov %r15, %rax
    imul $40, %rax
    movsd %xmm0, (%r11,%rax)
    movsd %xmm0, 8(%r11,%rax)
    movsd %xmm0, 16(%r11,%rax)
    movsd %xmm0, 24(%r11,%rax)
    movsd %xmm0, 32(%r11,%rax)
    
.Lnext_face:
    inc %r15
    jmp .Lface_loop
    
.Lface_loop_end:
    add $0x300, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
