.globl spark_rkupdate
spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    subq $160, %rsp
    
    # Save parameters on stack
    movsd %xmm0, 0(%rsp)    # dt
    movsd %xmm1, 8(%rsp)    # dx
    movsd %xmm2, 16(%rsp)   # c1
    movsd %xmm3, 24(%rsp)   # c2
    movsd %xmm4, 32(%rsp)   # c3
    movsd %xmm5, 40(%rsp)   # smalldens
    movsd %xmm6, 48(%rsp)   # smalle
    
    # Compute and save scale = -c3 * dt / dx
    movsd 32(%rsp), %xmm7   # c3
    mulsd 0(%rsp), %xmm7    # c3 * dt
    divsd 8(%rsp), %xmm7    # c3 * dt / dx
    # Negate by flipping sign bit
    movq %xmm7, %r12
    movabsq $0x8000000000000000, %rax
    xorq %rax, %r12
    movq %r12, %xmm7
    movsd %xmm7, 56(%rsp)   # scale = -c3 * dt / dx
    
    # Store 0.5 constant
    movq $0x3fe0000000000000, %rax
    movsd %rax, 64(%rsp)
    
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
    # Save vz and E on stack since we use xmm0, xmm1 for computation
    movsd 24(%rdx,%r9,8), %xmm0
    movsd %xmm0, 72(%rsp)            # vz (temporary)
    movsd 32(%rdx,%r9,8), %xmm1
    movsd %xmm1, 80(%rsp)            # E (temporary)
    
    # W[0] = c1*rho0 + c2*rho + scale*(flux[i+1][0] - flux[i][0])
    movsd 16(%rsp), %xmm0            # c1
    movsd %xmm8, %xmm2
    mulsd %xmm0, %xmm2               # c1*rho0
    movsd 24(%rsp), %xmm0            # c2
    movsd %xmm13, %xmm3
    mulsd %xmm0, %xmm3               # c2*rho
    addsd %xmm3, %xmm2
    movsd (%rcx,%r10,8), %xmm3
    movsd 40(%rcx,%r10,8), %xmm4
    subsd %xmm3, %xmm4               # flux[i+1][0] - flux[i][0]
    movsd 56(%rsp), %xmm3            # scale
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 88(%rsp)            # W[0]
    
    # W[1] = c1*rho0*vx0 + c2*rho*vx + scale*(flux[i+1][1] - flux[i][1])
    movsd 16(%rsp), %xmm0
    movsd %xmm8, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm0, %xmm2
    movsd 24(%rsp), %xmm0
    movsd %xmm13, %xmm3
    mulsd %xmm14, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    movsd 8(%rcx,%r10,8), %xmm3
    movsd 48(%rcx,%r10,8), %xmm4
    subsd %xmm3, %xmm4
    movsd 56(%rsp), %xmm3
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 96(%rsp)            # W[1]
    
    # W[2] = c1*rho0*vy0 + c2*rho*vy + scale*(flux[i+1][2] - flux[i][2])
    movsd 16(%rsp), %xmm0
    movsd %xmm8, %xmm2
    mulsd %xmm10, %xmm2
    mulsd %xmm0, %xmm2
    movsd 24(%rsp), %xmm0
    movsd %xmm13, %xmm3
    mulsd %xmm15, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    movsd 16(%rcx,%r10,8), %xmm3
    movsd 56(%rcx,%r10,8), %xmm4
    subsd %xmm3, %xmm4
    movsd 56(%rsp), %xmm3
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 104(%rsp)           # W[2]
    
    # W[3] = c1*rho0*vz0 + c2*rho*vz + scale*(flux[i+1][3] - flux[i][3])
    movsd 16(%rsp), %xmm0
    movsd %xmm8, %xmm2
    mulsd %xmm11, %xmm2
    mulsd %xmm0, %xmm2
    movsd 24(%rsp), %xmm0
    movsd %xmm13, %xmm3
    movsd 72(%rsp), %xmm4            # vz
    mulsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%rcx,%r10,8), %xmm3
    movsd 64(%rcx,%r10,8), %xmm4
    subsd %xmm3, %xmm4
    movsd 56(%rsp), %xmm3
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 112(%rsp)           # W[3]
    
    # W[4] = c1*rho0*E0 + c2*rho*E + scale*(flux[i+1][4] - flux[i][4])
    movsd 16(%rsp), %xmm0
    movsd %xmm8, %xmm2
    mulsd %xmm12, %xmm2
    mulsd %xmm0, %xmm2
    movsd 24(%rsp), %xmm0
    movsd %xmm13, %xmm3
    movsd 80(%rsp), %xmm4            # E
    mulsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    movsd 32(%rcx,%r10,8), %xmm3
    movsd 72(%rcx,%r10,8), %xmm4
    subsd %xmm3, %xmm4
    movsd 56(%rsp), %xmm3
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 120(%rsp)           # W[4]
    
    # rho' = max(W[0], smalldens)
    movsd 88(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    
    # vx' = W[1] / rho'
    movsd 96(%rsp), %xmm1
    divsd %xmm0, %xmm1
    
    # vy' = W[2] / rho'
    movsd 104(%rsp), %xmm2
    divsd %xmm0, %xmm2
    
    # vz' = W[3] / rho'
    movsd 112(%rsp), %xmm3
    divsd %xmm0, %xmm3
    
    # E' = max(W[4] / rho', smalle)
    movsd 120(%rsp), %xmm4
    divsd %xmm0, %xmm4
    movsd 48(%rsp), %xmm5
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
    movsd 64(%rsp), %xmm7            # 0.5
    mulsd %xmm7, %xmm6
    
    # e' = max(E' - KE, smalle)
    movsd %xmm4, %xmm7
    subsd %xmm6, %xmm7
    movsd 48(%rsp), %xmm5
    maxsd %xmm5, %xmm7
    
    # Store results: rho', vx', vy', vz', E', e'
    movsd %xmm0, (%rdx,%r9,8)
    movsd %xmm1, 8(%rdx,%r9,8)
    movsd %xmm2, 16(%rdx,%r9,8)
    movsd %xmm3, 24(%rdx,%r9,8)
    movsd %xmm4, 32(%rdx,%r9,8)
    movsd %xmm7, 40(%rdx,%r9,8)
    
    incq %r8
    jmp .loop
    
.done:
    addq $160, %rsp
    popq %r12
    popq %rbp
    ret
