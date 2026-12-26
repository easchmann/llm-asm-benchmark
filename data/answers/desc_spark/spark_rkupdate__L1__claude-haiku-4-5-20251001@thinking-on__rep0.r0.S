.globl spark_rkupdate
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Save input parameters
    movsd %xmm0, -8(%rbp)       # dt
    movsd %xmm1, -16(%rbp)      # dx
    movsd %xmm2, -24(%rbp)      # c1
    movsd %xmm3, -32(%rbp)      # c2
    movsd %xmm4, -40(%rbp)      # c3
    movsd %xmm5, -48(%rbp)      # smalldens
    movsd %xmm6, -56(%rbp)      # smalle
    
    # Precompute dt/dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)
    
    # Precompute c3 * (dt/dx)
    movsd -40(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)
    
    xor %r12, %r12              # i = 0
    
.L_loop:
    cmp %r12, %rdi
    jge .L_done
    
    # Cell offset: i * 48
    mov %r12, %r13
    lea (%r13, %r13, 2), %r13   # r13 = 3*i
    shl $4, %r13                # r13 = 48*i
    
    # Flux face offsets
    mov %r12, %r14
    imul $40, %r14              # r14 = 40*i
    
    mov %r12, %r15
    add $1, %r15
    imul $40, %r15              # r15 = 40*(i+1)
    
    # Load s0[i]
    movsd (%rsi, %r13), %xmm7   # rho0
    movsd 8(%rsi, %r13), %xmm8  # vx0
    movsd 16(%rsi, %r13), %xmm9 # vy0
    movsd 24(%rsi, %r13), %xmm10 # vz0
    movsd 32(%rsi, %r13), %xmm11 # E0
    
    # Load s[i]
    movsd (%rdx, %r13), %xmm0   # rho
    movsd 8(%rdx, %r13), %xmm1  # vx
    movsd 16(%rdx, %r13), %xmm2 # vy
    movsd 24(%rdx, %r13), %xmm3 # vz
    movsd 32(%rdx, %r13), %xmm4 # E
    
    # W[0] = c1*rho0 + c2*rho - c3*(dt/dx)*(flux[i+1][0] - flux[i][0])
    movsd (%rcx, %r15), %xmm5
    subsd (%rcx, %r14), %xmm5
    movsd -24(%rbp), %xmm6
    movsd %xmm7, %xmm12
    mulsd %xmm6, %xmm12
    movsd -32(%rbp), %xmm6
    movsd %xmm0, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    movsd -72(%rbp), %xmm6
    movsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm12, -80(%rbp)
    
    # W[1] = c1*rho0*vx0 + c2*rho*vx - c3*(dt/dx)*(flux[i+1][1] - flux[i][1])
    movsd 8(%rcx, %r15), %xmm5
    subsd 8(%rcx, %r14), %xmm5
    movsd -24(%rbp), %xmm6
    movsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    mulsd %xmm6, %xmm12
    movsd -32(%rbp), %xmm6
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    movsd -72(%rbp), %xmm6
    movsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm12, -88(%rbp)
    
    # W[2]
    movsd 16(%rcx, %r15), %xmm5
    subsd 16(%rcx, %r14), %xmm5
    movsd -24(%rbp), %xmm6
    movsd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    mulsd %xmm6, %xmm12
    movsd -32(%rbp), %xmm6
    movsd %xmm0, %xmm13
    mulsd %xmm2, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    movsd -72(%rbp), %xmm6
    movsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm12, -96(%rbp)
    
    # W[3]
    movsd 24(%rcx, %r15), %xmm5
    subsd 24(%rcx, %r14), %xmm5
    movsd -24(%rbp), %xmm6
    movsd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    mulsd %xmm6, %xmm12
    movsd -32(%rbp), %xmm6
    movsd %xmm0, %xmm13
    mulsd %xmm3, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    movsd -72(%rbp), %xmm6
    movsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm12, -104(%rbp)
    
    # W[4]
    movsd 32(%rcx, %r15), %xmm5
    subsd 32(%rcx, %r14), %xmm5
    movsd -24(%rbp), %xmm6
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    mulsd %xmm6, %xmm12
    movsd -32(%rbp), %xmm6
    movsd %xmm0, %xmm13
    mulsd %xmm4, %xmm13
    mulsd %xmm6, %xmm13
    addsd %xmm13, %xmm12
    movsd -72(%rbp), %xmm6
    movsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm12, -112(%rbp)
    
    # rho' = max(W[0], smalldens)
    movsd -80(%rbp), %xmm5
    movsd -48(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)
    
    # vx' = W[1]/rho'
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -128(%rbp)
    
    # vy' = W[2]/rho'
    movsd -96(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -136(%rbp)
    
    # vz' = W[3]/rho'
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -144(%rbp)
    
    # E' = max(W[4]/rho', smalle)
    movsd -112(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd -56(%rbp), %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm6, -152(%rbp)
    
    # v_sq = vx'^2 + vy'^2 + vz'^2
    movsd -128(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    # e' = max(E' - 0.5*v_sq, smalle)
    # Compute 0.5 as rho'/(2*rho')
    movsd -120(%rbp), %xmm1
    addsd %xmm1, %xmm1
    movsd -120(%rbp), %xmm2
    divsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movsd -152(%rbp), %xmm1
    subsd %xmm0, %xmm1
    movsd -56(%rbp), %xmm0
    maxsd %xmm0, %xmm1
    movsd %xmm1, -160(%rbp)
    
    # Write results back to s[i]
    movsd -120(%rbp), %xmm0
    movsd %xmm0, (%rdx, %r13)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 8(%rdx, %r13)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 16(%rdx, %r13)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 24(%rdx, %r13)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 32(%rdx, %r13)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 40(%rdx, %r13)
    
    add $1, %r12
    jmp .L_loop
    
.L_done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
