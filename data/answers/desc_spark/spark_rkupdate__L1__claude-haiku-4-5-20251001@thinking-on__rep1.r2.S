.globl spark_rkupdate
spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $104, %rsp
    
    # Arguments (System V x86-64 ABI):
    # %rdi = n
    # %rsi = s0
    # %rdx = s
    # %rcx = flux
    # %xmm0 = dt
    # %xmm1 = dx
    # %xmm2 = c1
    # %xmm3 = c2
    # %xmm4 = c3
    # %xmm5 = smalldens
    # %xmm6 = smalle
    
    # Save scalar arguments to stack
    movsd %xmm2, 96(%rsp)   # c1
    movsd %xmm3, 88(%rsp)   # c2
    movsd %xmm5, 72(%rsp)   # smalldens
    movsd %xmm6, 64(%rsp)   # smalle
    
    # Compute scale = -c3 * dt / dx
    movsd %xmm4, %xmm7      # xmm7 = c3
    mulsd %xmm0, %xmm7      # xmm7 = c3 * dt
    divsd %xmm1, %xmm7      # xmm7 = c3 * dt / dx
    
    # Negate xmm7 by flipping sign bit
    movq %xmm7, %r11        # r11 = bit pattern of xmm7
    movabsq $0x8000000000000000, %r12
    xorq %r12, %r11
    movq %r11, %xmm7        # xmm7 = -xmm7
    
    movsd %xmm7, 80(%rsp)   # Save scale
    
    # Store 0.5 constant
    movq $0x3fc0000000000000, %rax
    movq %rax, 56(%rsp)
    
    testq %rdi, %rdi
    jz .done
    
    xorq %r8, %r8           # i = 0
    
.loop:
    cmpq %rdi, %r8
    jge .done
    
    # Compute array indices: r9 = 6*i, r10 = 5*i
    movq %r8, %r9
    imulq $6, %r9
    movq %r8, %r10
    imulq $5, %r10
    
    # Load from s0[6*i]
    movsd (%rsi,%r9,8), %xmm8        # rho0
    movsd 8(%rsi,%r9,8), %xmm9       # vx0
    movsd 16(%rsi,%r9,8), %xmm10     # vy0
    movsd 24(%rsi,%r9,8), %xmm11     # vz0
    movsd 32(%rsi,%r9,8), %xmm12     # E0
    
    # Load from s[6*i]
    movsd (%rdx,%r9,8), %xmm13       # rho
    movsd 8(%rdx,%r9,8), %xmm14      # vx
    movsd 16(%rdx,%r9,8), %xmm15     # vy
    movsd 24(%rdx,%r9,8), %xmm0      # vz
    movsd 32(%rdx,%r9,8), %xmm1      # E
    
    # Save vz and E from s for later use
    movsd %xmm0, 48(%rsp)
    movsd %xmm1, 40(%rsp)
    
    # Compute W[0] = c1*rho0 + c2*rho + scale*(flux[i+1][0] - flux[i][0])
    movsd 96(%rsp), %xmm2
    movsd %xmm8, %xmm0
    mulsd %xmm2, %xmm0
    movsd 88(%rsp), %xmm2
    movsd %xmm13, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd (%rcx,%r10,8), %xmm1
    movsd 40(%rcx,%r10,8), %xmm2
    subsd %xmm1, %xmm2
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%rsp)
    
    # Compute W[1] = c1*rho0*vx0 + c2*rho*vx + scale*(flux[i+1][1] - flux[i][1])
    movsd 96(%rsp), %xmm2
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm2, %xmm0
    movsd 88(%rsp), %xmm2
    movsd %xmm13, %xmm1
    mulsd %xmm14, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 8(%rcx,%r10,8), %xmm1
    movsd 48(%rcx,%r10,8), %xmm2
    subsd %xmm1, %xmm2
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%rsp)
    
    # Compute W[2] = c1*rho0*vy0 + c2*rho*vy + scale*(flux[i+1][2] - flux[i][2])
    movsd 96(%rsp), %xmm2
    movsd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    mulsd %xmm2, %xmm0
    movsd 88(%rsp), %xmm2
    movsd %xmm13, %xmm1
    mulsd %xmm15, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 16(%rcx,%r10,8), %xmm1
    movsd 56(%rcx,%r10,8), %xmm2
    subsd %xmm1, %xmm2
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%rsp)
    
    # Compute W[3] = c1*rho0*vz0 + c2*rho*vz + scale*(flux[i+1][3] - flux[i][3])
    movsd 96(%rsp), %xmm2
    movsd %xmm8, %xmm0
    mulsd %xmm11, %xmm0
    mulsd %xmm2, %xmm0
    movsd 88(%rsp), %xmm2
    movsd %xmm13, %xmm1
    movsd 48(%rsp), %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 24(%rcx,%r10,8), %xmm1
    movsd 64(%rcx,%r10,8), %xmm2
    subsd %xmm1, %xmm2
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%rsp)
    
    # Compute W[4] = c1*rho0*E0 + c2*rho*E + scale*(flux[i+1][4] - flux[i][4])
    movsd 96(%rsp), %xmm2
    movsd %xmm8, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm2, %xmm0
    movsd 88(%rsp), %xmm2
    movsd %xmm13, %xmm1
    movsd 40(%rsp), %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 32(%rcx,%r10,8), %xmm1
    movsd 72(%rcx,%r10,8), %xmm2
    subsd %xmm1, %xmm2
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 0(%rsp)
    
    # Compute new primitives from W
    # rho_new = max(W[0], smalldens)
    movsd 32(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    
    # vx_new = W[1] / rho_new
    movsd 24(%rsp), %xmm1
    divsd %xmm0, %xmm1
    
    # vy_new = W[2] / rho_new
    movsd 16(%rsp), %xmm2
    divsd %xmm0, %xmm2
    
    # vz_new = W[3] / rho_new
    movsd 8(%rsp), %xmm3
    divsd %xmm0, %xmm3
    
    # E_new = max(W[4] / rho_new, smalle)
    movsd 0(%rsp), %xmm4
    divsd %xmm0, %xmm4
    movsd 64(%rsp), %xmm5
    maxsd %xmm5, %xmm4
    
    # Compute kinetic energy: 0.5 * (vx_new^2 + vy_new^2 + vz_new^2)
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd 56(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    
    # e_new = max(E_new - KE, smalle)
    movsd %xmm4, %xmm7
    subsd %xmm6, %xmm7
    movsd 64(%rsp), %xmm5
    maxsd %xmm5, %xmm7
    
    # Store results back to s[6*i]
    movsd %xmm0, (%rdx,%r9,8)
    movsd %xmm1, 8(%rdx,%r9,8)
    movsd %xmm2, 16(%rdx,%r9,8)
    movsd %xmm3, 24(%rdx,%r9,8)
    movsd %xmm4, 32(%rdx,%r9,8)
    movsd %xmm7, 40(%rdx,%r9,8)
    
    incq %r8
    jmp .loop
    
.done:
    addq $104, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
