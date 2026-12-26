.globl spark_rkupdate
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $160, %rsp
    
    # Save floating-point parameters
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
    
    xor %r8, %r8                # i = 0
    
.L_loop:
    cmp %r8, %rdi
    jle .L_done                 # FIX: was jge - exit when i >= n
    
    # Cell offset: i * 48 (6 doubles per cell, 8 bytes each)
    mov %r8, %r9
    imul $48, %r9
    
    # Flux face offsets: 40*f (5 elements per face, 8 bytes each)
    mov %r8, %r10
    imul $40, %r10              # r10 = 40*i
    mov %r8, %r11
    add $1, %r11
    imul $40, %r11              # r11 = 40*(i+1)
    
    # Load s0[i]: rho0, vx0, vy0, vz0, E0
    movsd (%rsi, %r9), %xmm7    # rho0
    movsd 8(%rsi, %r9), %xmm8   # vx0
    movsd 16(%rsi, %r9), %xmm9  # vy0
    movsd 24(%rsi, %r9), %xmm10 # vz0
    movsd 32(%rsi, %r9), %xmm11 # E0
    
    # Load s[i]: rho, vx, vy, vz, E
    movsd (%rdx, %r9), %xmm0    # rho
    movsd 8(%rdx, %r9), %xmm1   # vx
    movsd 16(%rdx, %r9), %xmm2  # vy
    movsd 24(%rdx, %r9), %xmm3  # vz
    movsd 32(%rdx, %r9), %xmm4  # E
    
    # Compute W[0]
    movsd -24(%rbp), %xmm12     # c1
    movsd %xmm7, %xmm13
    mulsd %xmm12, %xmm13        # c1*rho0
    movsd -32(%rbp), %xmm12     # c2
    movsd %xmm0, %xmm14
    mulsd %xmm12, %xmm14        # c2*rho
    addsd %xmm14, %xmm13
    movsd (%rcx, %r11), %xmm12  # flux[i+1][0]
    subsd (%rcx, %r10), %xmm12  # flux[i+1][0] - flux[i][0]
    movsd -72(%rbp), %xmm14
    mulsd %xmm12, %xmm14
    subsd %xmm14, %xmm13
    movsd %xmm13, -80(%rbp)     # W[0]
    
    # Compute W[1]
    movsd -24(%rbp), %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm8, %xmm13
    mulsd %xmm12, %xmm13        # c1*rho0*vx0
    movsd -32(%rbp), %xmm12
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm12, %xmm14        # c2*rho*vx
    addsd %xmm14, %xmm13
    movsd 8(%rcx, %r11), %xmm12
    subsd 8(%rcx, %r10), %xmm12
    movsd -72(%rbp), %xmm14
    mulsd %xmm12, %xmm14
    subsd %xmm14, %xmm13
    movsd %xmm13, -88(%rbp)     # W[1]
    
    # Compute W[2]
    movsd -24(%rbp), %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm12, %xmm13
    movsd -32(%rbp), %xmm12
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm13
    movsd 16(%rcx, %r11), %xmm12
    subsd 16(%rcx, %r10), %xmm12
    movsd -72(%rbp), %xmm14
    mulsd %xmm12, %xmm14
    subsd %xmm14, %xmm13
    movsd %xmm13, -96(%rbp)     # W[2]
    
    # Compute W[3]
    movsd -24(%rbp), %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm10, %xmm13
    mulsd %xmm12, %xmm13
    movsd -32(%rbp), %xmm12
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm13
    movsd 24(%rcx, %r11), %xmm12
    subsd 24(%rcx, %r10), %xmm12
    movsd -72(%rbp), %xmm14
    mulsd %xmm12, %xmm14
    subsd %xmm14, %xmm13
    movsd %xmm13, -104(%rbp)    # W[3]
    
    # Compute W[4]
    movsd -24(%rbp), %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm11, %xmm13
    mulsd %xmm12, %xmm13
    movsd -32(%rbp), %xmm12
    movsd %xmm0, %xmm14
    mulsd %xmm4, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm13
    movsd 32(%rcx, %r11), %xmm12
    subsd 32(%rcx, %r10), %xmm12
    movsd -72(%rbp), %xmm14
    mulsd %xmm12, %xmm14
    subsd %xmm14, %xmm13
    movsd %xmm13, -112(%rbp)    # W[4]
    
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
    # 0.5 * v_sq
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1          # 2 * v_sq
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2          # v_sq / (2*v_sq) = 0.5
    mulsd %xmm2, %xmm0          # 0.5 * v_sq
    
    movsd -152(%rbp), %xmm1
    subsd %xmm0, %xmm1          # E' - 0.5*v_sq
    movsd -56(%rbp), %xmm0
    maxsd %xmm0, %xmm1
    movsd %xmm1, -160(%rbp)     # e'
    
    # Write results back to s[i]
    movsd -120(%rbp), %xmm0
    movsd %xmm0, (%rdx, %r9)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 8(%rdx, %r9)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 16(%rdx, %r9)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 24(%rdx, %r9)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 32(%rdx, %r9)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 40(%rdx, %r9)
    
    add $1, %r8
    jmp .L_loop
    
.L_done:
    add $160, %rsp
    pop %rbp
    ret
