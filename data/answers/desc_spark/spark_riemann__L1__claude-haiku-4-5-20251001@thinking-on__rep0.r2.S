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
    
    # rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %rbx
    mov %r8, %r10
    mov %r9, %r11
    movsd %xmm0, (%rsp)
    
    lea .L0.5(%rip), %rax
    movsd (%rax), %xmm15
    
    xor %r15d, %r15d
.Lface_loop:
    cmp %r12, %r15
    ja .Lface_loop_end
    
    mov %r15, %rax
    imul $56, %rax
    
    # Load left state (qp[7*f])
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
    
    # Load right state (qm[7*(f+1)])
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
    xor %eax, %eax
    movsd (%rsp), %xmm7
    
    # Check rho_L: 0 < rho_L < tiny?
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
    movsd 16(%rsp), %xmm0
    addsd 120(%rsp), %xmm0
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
    
    # Compute F_L (stores at 168-200)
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
    
    # Compute F_R (stores at 208-240)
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
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lhlle_case1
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
    
.Lhlle_case1:
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1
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
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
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
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lhllc_fl
    # SL < 0, compute middle
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    movsd 64(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    subsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 8(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm1
    subsd 96(%rsp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd 64(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 8(%rsp), %xmm2
    movsd 136(%rsp), %xmm3
    subsd 16(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    
    divsd %xmm1, %xmm0
    movsd %xmm0, 248(%rsp)
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd 8(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    subsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 248(%rsp), %xmm1
    subsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    
    movsd 248(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lhllc_case_l
    
    # qs >= 0, check SR
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1
    movq %xmm1, %rax
    test %rax, %rax
    jnz .Lhllc_case_r
    # SR >= 0: use R state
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
    
.Lhllc_case_l:
    # qs < 0: use L state with SL
    movsd 136(%rsp), %xmm8
    movsd 8(%rsp), %xmm9
    subsd 16(%rsp), %xmm9
    
    mov %r15, %rax
    imul $40, %rax
    
    # F = F_L + SL * (U_star - U_L)
    # For star state: Us[i] = U_L[i] + (ps*qs - p_L*u_L)/d * (something)
    # This requires computing the full star state
    
    # U_star = (rho*(S-u)/d, rho*(S-u)/d * qs, rho*v*(S-u)/d, rho*w*(S-u)/d, ...)
    # where rho=rho_L, d = S - qs = SL - qs
    
    movsd %xmm8, %xmm10
    subsd 248(%rsp), %xmm10  # d = SL - qs
    
    # Component 0: F_L[0] + SL*(rho*(SL-u_L)/d - rho_L)
    movsd 168(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    subsd 8(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rax)
    
    # Component 1: F_L[1] + SL*(rho*(SL-u_L)/d*qs - rho_L*u_L)
    movsd 176(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    mulsd 248(%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r11,%rax)
    
    # Component 2: F_L[2] + SL*(rho*v*(SL-u_L)/d - rho_L*v_L)
    movsd 184(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 136(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    movsd 8(%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r11,%rax)
    
    # Component 3: similar to component 2
    movsd 192(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 32(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 136(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    movsd 8(%rsp), %xmm2
    mulsd 32(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r11,%rax)
    
    # Component 4: energy
    movsd 200(%rsp), %xmm0
    movsd 152(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    movsd 256(%rsp), %xmm2
    mulsd 248(%rsp), %xmm2
    movsd 40(%rsp), %xmm3
    mulsd 16(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm10, %xmm2
    addsd %xmm2, %xmm1
    subsd 152(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_case_r:
    # SR < 0: use R state with SR
    movsd 144(%rsp), %xmm8
    movsd 64(%rsp), %xmm9
    subsd 72(%rsp), %xmm9
    
    mov %r15, %rax
    imul $40, %rax
    
    movsd %xmm8, %xmm10
    subsd 248(%rsp), %xmm10
    
    movsd 208(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    subsd 64(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rax)
    
    movsd 216(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    mulsd 248(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    mulsd 72(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r11,%rax)
    
    movsd 224(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 144(%rsp), %xmm2
    subsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    movsd 64(%rsp), %xmm2
    mulsd 80(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r11,%rax)
    
    movsd 232(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 144(%rsp), %xmm2
    subsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    movsd 64(%rsp), %xmm2
    mulsd 88(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r11,%rax)
    
    movsd 240(%rsp), %xmm0
    movsd 160(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm10, %xmm1
    movsd 256(%rsp), %xmm2
    mulsd 248(%rsp), %xmm2
    movsd 96(%rsp), %xmm3
    mulsd 72(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm10, %xmm2
    addsd %xmm2, %xmm1
    subsd 160(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_fl:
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
