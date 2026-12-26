.globl ni_faceflux

.section .rodata
.align 8
one_third: .double 0.333333333333333
two_thirds: .double 0.666666666666667
five_sixths: .double 0.833333333333333
seven_sixths: .double 1.166666666666667
eleven_sixths: .double 1.833333333333333
one_sixth: .double 0.166666666666667
half: .double 0.5
eta_val: .double 1.0e-99
beta_eps: .double 1.0e-36

.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $336, %rsp
    
    mov %rdi, -8(%rbp)          # n
    mov %rsi, -16(%rbp)         # q
    mov %rdx, -24(%rbp)         # shock
    mov %rcx, -32(%rbp)         # hybrid
    movsd %xmm0, -40(%rbp)      # tiny
    movsd %xmm1, -48(%rbp)      # smalldens
    movsd %xmm2, -56(%rbp)      # smallpres
    movsd %xmm3, -64(%rbp)      # cvisc
    mov 16(%rbp), %rax
    mov %rax, -72(%rbp)         # flux
    
    xor %r10d, %r10d            # f = 0
    
.loop_faces:
    mov -8(%rbp), %rax
    cmp %r10, %rax
    jge .done_faces
    
    mov %r10, %r8               # A = f - 1
    dec %r8
    mov %r10, %r9               # B = f
    
    # Load primitive variables for cells A and B
    mov -16(%rbp), %rsi         # q pointer
    
    # Cell A (f-1)
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%rsi,%rax), %xmm4    # rho_A
    movsd 8(%rsi,%rax), %xmm5   # u_A
    movsd 16(%rsi,%rax), %xmm6  # v_A
    movsd 24(%rsi,%rax), %xmm7  # w_A
    movsd 32(%rsi,%rax), %xmm8  # p_A
    movsd 40(%rsi,%rax), %xmm9  # gamma_A
    movsd 48(%rsi,%rax), %xmm10 # eps_A
    
    # Cell B (f)
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%rsi,%rax), %xmm11   # rho_B
    movsd 8(%rsi,%rax), %xmm12  # u_B
    movsd 16(%rsi,%rax), %xmm13 # v_B
    movsd 24(%rsi,%rax), %xmm14 # w_B
    movsd 32(%rsi,%rax), %xmm15 # p_B
    movsd 40(%rsi,%rax), %xmm0  # gamma_B
    movsd %xmm0, -80(%rbp)
    movsd 48(%rsi,%rax), %xmm0  # eps_B
    movsd %xmm0, -88(%rbp)
    
    # Compute sound speeds
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -96(%rbp)      # c_A
    
    movsd -80(%rbp), %xmm0
    mulsd %xmm15, %xmm0
    divsd %xmm11, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -104(%rbp)     # c_B
    
    # Compute S_L = min(u_A - c_A, u_B - c_B)
    movsd %xmm5, %xmm0
    subsd -96(%rbp), %xmm0
    movsd %xmm12, %xmm1
    subsd -104(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe .sl_is_first
    movsd %xmm1, %xmm0
.sl_is_first:
    movsd %xmm0, -112(%rbp)     # S_L
    
    # Compute S_R = max(u_A + c_A, u_B + c_B)
    movsd %xmm5, %xmm0
    addsd -96(%rbp), %xmm0
    movsd %xmm12, %xmm1
    addsd -104(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .sr_is_first
    movsd %xmm1, %xmm0
.sr_is_first:
    movsd %xmm0, -120(%rbp)     # S_R
    
    # Check tiny values
    movsd -40(%rbp), %xmm0      # tiny
    ucomisd %xmm0, %xmm4
    jna .zero_flux
    ucomisd %xmm0, %xmm11
    jna .zero_flux
    ucomisd %xmm0, %xmm8
    jna .zero_flux
    ucomisd %xmm0, %xmm15
    jna .zero_flux
    
    # Apply floors
    movsd -48(%rbp), %xmm0      # smalldens
    ucomisd %xmm4, %xmm0
    jbe .rho_a_ok2
    movsd %xmm0, %xmm4
.rho_a_ok2:
    ucomisd %xmm11, %xmm0
    jbe .rho_b_ok2
    movsd %xmm0, %xmm11
.rho_b_ok2:
    
    movsd -56(%rbp), %xmm0      # smallpres
    ucomisd %xmm8, %xmm0
    jbe .p_a_ok2
    movsd %xmm0, %xmm8
.p_a_ok2:
    ucomisd %xmm15, %xmm0
    jbe .p_b_ok2
    movsd %xmm0, %xmm15
.p_b_ok2:
    
    # Compute q* for HLLC
    movsd -120(%rbp), %xmm0     # S_R
    subsd %xmm12, %xmm0
    movsd %xmm0, -128(%rbp)     # S_R - u_B
    
    movsd -112(%rbp), %xmm0     # S_L
    subsd %xmm5, %xmm0
    movsd %xmm0, -136(%rbp)     # S_L - u_A
    
    # Numerator: rho_B*u_B*(S_R-u_B) - rho_A*u_A*(S_L-u_A) + p_A - p_B
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd -128(%rbp), %xmm0
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    mulsd -136(%rbp), %xmm1
    
    subsd %xmm1, %xmm0
    addsd %xmm8, %xmm0
    subsd %xmm15, %xmm0
    movsd %xmm0, -144(%rbp)
    
    # Denominator: rho_B*(S_R-u_B) - rho_A*(S_L-u_A)
    movsd %xmm11, %xmm0
    mulsd -128(%rbp), %xmm0
    movsd %xmm4, %xmm1
    mulsd -136(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)
    
    # q* = num/denom
    movsd -144(%rbp), %xmm0
    divsd -152(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)     # q*
    
    # Compute F_L
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0          # rho_A * u_A
    movsd %xmm0, -168(%rbp)     # F_L[0]
    
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1
    movsd %xmm1, -176(%rbp)     # F_L[1]
    
    movsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, -184(%rbp)     # F_L[2]
    
    movsd %xmm0, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, -192(%rbp)     # F_L[3]
    
    # E_A = 0.5*rho_A*|u_A|^2 + eps_A
    movsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm1
    mulsd half(%rip), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm10, %xmm1
    addsd %xmm8, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, -200(%rbp)     # F_L[4]
    
    # Compute F_R
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0         # rho_B * u_B
    movsd %xmm0, -208(%rbp)     # F_R[0]
    
    movsd %xmm0, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm15, %xmm1
    movsd %xmm1, -216(%rbp)     # F_R[1]
    
    movsd %xmm0, %xmm1
    mulsd %xmm13, %xmm1
    movsd %xmm1, -224(%rbp)     # F_R[2]
    
    movsd %xmm0, %xmm1
    mulsd %xmm14, %xmm1
    movsd %xmm1, -232(%rbp)     # F_R[3]
    
    # E_B = 0.5*rho_B*|u_B|^2 + eps_B
    movsd %xmm12, %xmm1
    mulsd %xmm12, %xmm1
    movsd %xmm13, %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm1
    mulsd half(%rip), %xmm1
    mulsd %xmm11, %xmm1
    addsd -88(%rbp), %xmm1
    addsd %xmm15, %xmm1
    mulsd %xmm12, %xmm1
    movsd %xmm1, -240(%rbp)     # F_R[4]
    
    # Select flux based on wave speeds
    movsd -112(%rbp), %xmm0     # S_L
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .use_fl
    
    movsd -160(%rbp), %xmm0     # q*
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .use_fl_star
    
    movsd -120(%rbp), %xmm0     # S_R
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jae .use_fr
    
    # S_L < 0, q* < 0, S_R > 0: use middle state
    jmp .use_middle
    
.use_fl:
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    jmp .add_visc
    
.use_fl_star:
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    jmp .add_visc
    
.use_fr:
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    jmp .add_visc
    
.use_middle:
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    
.add_visc:
    movsd -64(%rbp), %xmm0      # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .write_flux
    
    movsd %xmm5, %xmm1
    subsd %xmm12, %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jae .visc_pos
    xorpd %xmm1, %xmm1
.visc_pos:
    mulsd %xmm0, %xmm1
    
    movsd -248(%rbp), %xmm2
    movsd %xmm4, %xmm3
    subsd %xmm11, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -248(%rbp)
    
    movsd -256(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    subsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -256(%rbp)
    
    movsd -264(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm11, %xmm0
    mulsd %xmm13, %xmm0
    subsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -264(%rbp)
    
    movsd -272(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm11, %xmm0
    mulsd %xmm14, %xmm0
    subsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -272(%rbp)
    
    movsd -280(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm6, %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm3
    movsd %xmm7, %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm3
    mulsd half(%rip), %xmm3
    addsd %xmm10, %xmm3
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm13, %xmm4
    mulsd %xmm13, %xmm4
    addsd %xmm4, %xmm0
    movsd %xmm14, %xmm4
    mulsd %xmm14, %xmm4
    addsd %xmm4, %xmm0
    mulsd half(%rip), %xmm0
    addsd -88(%rbp), %xmm0
    
    subsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -280(%rbp)
    
.write_flux:
    mov -72(%rbp), %rbx         # flux pointer
    mov %r10, %rax
    imul $40, %rax
    
    movsd -248(%rbp), %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 8(%rbx,%rax)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 16(%rbx,%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 24(%rbx,%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r10
    jmp .loop_faces
    
.zero_flux:
    mov -72(%rbp), %rbx
    mov %r10, %rax
    imul $40, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r10
    jmp .loop_faces
    
.done_faces:
    add $336, %rsp
    pop %rbp
    ret
