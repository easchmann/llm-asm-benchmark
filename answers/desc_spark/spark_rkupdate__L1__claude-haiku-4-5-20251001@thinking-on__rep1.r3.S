.globl spark_rkupdate
spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    
    subq $80, %rsp
    
    # Arguments in System V AMD64 ABI:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle
    
    # Save parameters on stack
    movsd %xmm2, -8(%rbp)    # c1
    movsd %xmm3, -16(%rbp)   # c2
    movsd %xmm5, -24(%rbp)   # smalldens
    movsd %xmm6, -32(%rbp)   # smalle
    
    # Compute and save scale = -c3 * dt / dx
    movsd %xmm4, %xmm7
    mulsd %xmm0, %xmm7      # c3 * dt
    divsd %xmm1, %xmm7      # c3 * dt / dx
    # Negate by flipping sign bit
    movq %xmm7, %r12
    movabsq $0x8000000000000000, %r13
    xorq %r13, %r12
    movq %r12, %xmm7
    movsd %xmm7, -40(%rbp)  # scale
    
    # Store 0.5 constant
    movq $0x3fc0000000000000, %rax
    movq %rax, -48(%rbp)
    
    testq %rdi, %rdi
    jz .done
    
    xorq %r8, %r8           # i = 0
    
.loop:
    cmpq %rdi, %r8
    jge .done
    
    # Compute indices
    movq %r8, %r9
    imulq $6, %r9           # r9 = 6*i
    movq %r8, %r10
    imulq $5, %r10          # r10 = 5*i
    
    # Load s0[6*i+0..4]
    movsd (%rsi,%r9,8), %xmm8        # rho0
    movsd 8(%rsi,%r9,8), %xmm9       # vx0
    movsd 16(%rsi,%r9,8), %xmm10     # vy0
    movsd 24(%rsi,%r9,8), %xmm11     # vz0
    movsd 32(%rsi,%r9,8), %xmm12     # E0
    
    # Load s[6*i+0..4]
    movsd (%rdx,%r9,8), %xmm13       # rho
    movsd 8(%rdx,%r9,8), %xmm14      # vx
    movsd 16(%rdx,%r9,8), %xmm15     # vy
    movsd 24(%rdx,%r9,8), %xmm0      # vz
    movsd 32(%rdx,%r9,8), %xmm1      # E
    
    # Compute W values on stack using local space
    # W[0] = c1*rho0 + c2*rho + scale*(flux[i+1][0] - flux[i][0])
    movsd -8(%rbp), %xmm2
    movsd %xmm8, %xmm3
    mulsd %xmm2, %xmm3              # c1*rho0
    movsd -16(%rbp), %xmm2
    movsd %xmm13, %xmm4
    mulsd %xmm2, %xmm4              # c2*rho
    addsd %xmm4, %xmm3
    
    movsd (%rcx,%r10,8), %xmm4
    movsd 40(%rcx,%r10,8), %xmm5
    subsd %xmm4, %xmm5              # flux[i+1][0] - flux[i][0]
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, -56(%rbp)          # W[0]
    
    # W[1] = c1*rho0*vx0 + c2*rho*vx + scale*(flux[i+1][1] - flux[i][1])
    movsd -8(%rbp), %xmm2
    movsd %xmm8, %xmm3
    mulsd %xmm9, %xmm3
    mulsd %xmm2, %xmm3              # c1*rho0*vx0
    movsd -16(%rbp), %xmm2
    movsd %xmm13, %xmm4
    mulsd %xmm14, %xmm4
    mulsd %xmm2, %xmm4              # c2*rho*vx
    addsd %xmm4, %xmm3
    
    movsd 8(%rcx,%r10,8), %xmm4
    movsd 48(%rcx,%r10,8), %xmm5
    subsd %xmm4, %xmm5
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, -64(%rbp)          # W[1]
    
    # W[2] = c1*rho0*vy0 + c2*rho*vy + scale*(flux[i+1][2] - flux[i][2])
    movsd -8(%rbp), %xmm2
    movsd %xmm8, %xmm3
    mulsd %xmm10, %xmm3
    mulsd %xmm2, %xmm3
    movsd -16(%rbp), %xmm2
    movsd %xmm13, %xmm4
    mulsd %xmm15, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    
    movsd 16(%rcx,%r10,8), %xmm4
    movsd 56(%rcx,%r10,8), %xmm5
    subsd %xmm4, %xmm5
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, -72(%rbp)          # W[2]
    
    # W[3] = c1*rho0*vz0 + c2*rho*vz + scale*(flux[i+1][3] - flux[i][3])
    movsd -8(%rbp), %xmm2
    movsd %xmm8, %xmm3
    mulsd %xmm11, %xmm3
    mulsd %xmm2, %xmm3
    movsd -16(%rbp), %xmm2
    movsd %xmm13, %xmm4
    mulsd %xmm0, %xmm4              # rho*vz (from xmm0)
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    
    movsd 24(%rcx,%r10,8), %xmm4
    movsd 64(%rcx,%r10,8), %xmm5
    subsd %xmm4, %xmm5
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, -80(%rbp)          # W[3]
    
    # W[4] = c1*rho0*E0 + c2*rho*E + scale*(flux[i+1][4] - flux[i][4])
    movsd -8(%rbp), %xmm2
    movsd %xmm8, %xmm3
    mulsd %xmm12, %xmm3
    mulsd %xmm2, %xmm3
    movsd -16(%rbp), %xmm2
    movsd %xmm13, %xmm4
    mulsd %xmm1, %xmm4              # rho*E (from xmm1)
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    
    movsd 32(%rcx,%r10,8), %xmm4
    movsd 72(%rcx,%r10,8), %xmm5
    subsd %xmm4, %xmm5
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 0(%rsp)            # W[4] on local stack
    
    # Now compute primitives from W
    # rho' = max(W[0], smalldens)
    movsd -56(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    
    # vx' = W[1] / rho'
    movsd -64(%rbp), %xmm1
    divsd %xmm0, %xmm1
    
    # vy' = W[2] / rho'
    movsd -72(%rbp), %xmm2
    divsd %xmm0, %xmm2
    
    # vz' = W[3] / rho'
    movsd -80(%rbp), %xmm3
    divsd %xmm0, %xmm3
    
    # E' = max(W[4] / rho', smalle)
    movsd 0(%rsp), %xmm4
    divsd %xmm0, %xmm4
    movsd -32(%rbp), %xmm5
    maxsd %xmm5, %xmm4
    
    # Compute kinetic energy: 0.5 * (vx'^2 + vy'^2 + vz'^2)
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd -48(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    
    # e' = max(E' - KE, smalle)
    movsd %xmm4, %xmm7
    subsd %xmm6, %xmm7
    movsd -32(%rbp), %xmm5
    maxsd %xmm5, %xmm7
    
    # Store results
    movsd %xmm0, (%rdx,%r9,8)
    movsd %xmm1, 8(%rdx,%r9,8)
    movsd %xmm2, 16(%rdx,%r9,8)
    movsd %xmm3, 24(%rdx,%r9,8)
    movsd %xmm4, 32(%rdx,%r9,8)
    movsd %xmm7, 40(%rdx,%r9,8)
    
    incq %r8
    jmp .loop
    
.done:
    addq $80, %rsp
    popq %r13
    popq %r12
    popq %rbp
    ret
