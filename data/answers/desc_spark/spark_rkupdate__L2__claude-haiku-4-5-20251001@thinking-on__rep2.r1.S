.globl spark_rkupdate
spark_rkupdate:
    # Arguments (System V AMD64 ABI):
    # edi: n
    # rsi: s0 (input state)
    # rdx: s (state array to update)
    # rcx: flux
    # xmm0: dt
    # xmm1: dx
    # xmm2: c1
    # xmm3: c2
    # xmm4: c3
    # xmm5: smalldens
    # xmm6: smalle
    
    pushq %rbx
    pushq %r12
    pushq %r13
    
    subq $128, %rsp
    
    # Save parameters to stack
    movsd %xmm0, 0(%rsp)    # dt
    movsd %xmm1, 8(%rsp)    # dx
    movsd %xmm2, 16(%rsp)   # c1
    movsd %xmm3, 24(%rsp)   # c2
    movsd %xmm4, 32(%rsp)   # c3
    movsd %xmm5, 40(%rsp)   # smalldens
    movsd %xmm6, 48(%rsp)   # smalle
    
    # Precompute theta = c3 * dt
    movsd %xmm4, %xmm7
    mulsd %xmm0, %xmm7
    movsd %xmm7, 56(%rsp)   # theta
    
    xorl %r12d, %r12d       # i = 0
    
.cell_loop:
    cmpl %edi, %r12d
    jge .cell_loop_end
    
    # Calculate indices
    movslq %r12d, %rax
    movq %rax, %r13
    imulq $48, %rax         # 6 * sizeof(double)
    imulq $40, %r13         # 5 * sizeof(double)
    
    # Load s0[i]
    movsd 0(%rsi,%rax), %xmm8
    movsd 8(%rsi,%rax), %xmm9
    movsd 16(%rsi,%rax), %xmm10
    movsd 24(%rsi,%rax), %xmm11
    movsd 32(%rsi,%rax), %xmm12
    
    # Compute a*U0
    movsd 16(%rsp), %xmm0  # c1
    
    movsd %xmm8, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd %xmm8, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm0, %xmm2
    
    movsd %xmm8, %xmm3
    mulsd %xmm10, %xmm3
    mulsd %xmm0, %xmm3
    
    movsd %xmm8, %xmm4
    mulsd %xmm11, %xmm4
    mulsd %xmm0, %xmm4
    
    movsd %xmm8, %xmm5
    mulsd %xmm12, %xmm5
    mulsd %xmm0, %xmm5
    
    # Save a*U0
    movsd %xmm1, 72(%rsp)
    movsd %xmm2, 80(%rsp)
    movsd %xmm3, 88(%rsp)
    movsd %xmm4, 96(%rsp)
    movsd %xmm5, 104(%rsp)
    
    # Load s[i]
    movsd 0(%rdx,%rax), %xmm8
    movsd 8(%rdx,%rax), %xmm9
    movsd 16(%rdx,%rax), %xmm10
    movsd 24(%rdx,%rax), %xmm11
    movsd 32(%rdx,%rax), %xmm12
    
    # Compute b*Us and add
    movsd 24(%rsp), %xmm0  # c2
    
    movsd 72(%rsp), %xmm1
    movsd %xmm8, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 80(%rsp), %xmm2
    movsd %xmm8, %xmm3
    mulsd %xmm9, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    
    movsd 88(%rsp), %xmm3
    movsd %xmm8, %xmm4
    mulsd %xmm10, %xmm4
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm3
    
    movsd 96(%rsp), %xmm4
    movsd %xmm8, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm5, %xmm4
    
    movsd 104(%rsp), %xmm5
    movsd %xmm8, %xmm6
    mulsd %xmm12, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    
    # Save (a*U0 + b*Us)
    movsd %xmm1, 72(%rsp)
    movsd %xmm2, 80(%rsp)
    movsd %xmm3, 88(%rsp)
    movsd %xmm4, 96(%rsp)
    movsd %xmm5, 104(%rsp)
    
    # Load flux[i]
    movsd 0(%rcx,%r13), %xmm6
    movsd 8(%rcx,%r13), %xmm7
    movsd 16(%rcx,%r13), %xmm8
    movsd 24(%rcx,%r13), %xmm9
    movsd 32(%rcx,%r13), %xmm10
    
    # Load flux[i+1]
    movq %r13, %r8
    addq $40, %r8
    movsd 0(%rcx,%r8), %xmm11
    movsd 8(%rcx,%r8), %xmm12
    movsd 16(%rcx,%r8), %xmm13
    movsd 24(%rcx,%r8), %xmm14
    movsd 32(%rcx,%r8), %xmm15
    
    # Compute (F+ - F-)
    subsd %xmm6, %xmm11
    subsd %xmm7, %xmm12
    subsd %xmm8, %xmm13
    subsd %xmm9, %xmm14
    subsd %xmm10, %xmm15
    
    # Divide by dx
    movsd 8(%rsp), %xmm0  # dx
    divsd %xmm0, %xmm11
    divsd %xmm0, %xmm12
    divsd %xmm0, %xmm13
    divsd %xmm0, %xmm14
    divsd %xmm0, %xmm15
    
    # Multiply by theta
    movsd 56(%rsp), %xmm0  # theta
    mulsd %xmm0, %xmm11
    mulsd %xmm0, %xmm12
    mulsd %xmm0, %xmm13
    mulsd %xmm0, %xmm14
    mulsd %xmm0, %xmm15
    
    # Compute U = (a*U0 + b*Us) - theta*DF
    movsd 72(%rsp), %xmm0
    subsd %xmm11, %xmm0
    
    movsd 80(%rsp), %xmm1
    subsd %xmm12, %xmm1
    
    movsd 88(%rsp), %xmm2
    subsd %xmm13, %xmm2
    
    movsd 96(%rsp), %xmm3
    subsd %xmm14, %xmm3
    
    movsd 104(%rsp), %xmm4
    subsd %xmm15, %xmm4
    
    # Save U
    movsd %xmm0, 72(%rsp)
    movsd %xmm1, 80(%rsp)
    movsd %xmm2, 88(%rsp)
    movsd %xmm3, 96(%rsp)
    movsd %xmm4, 104(%rsp)
    
    # rho+ = max(rho~, smalldens)
    movsd 40(%rsp), %xmm5
    maxsd %xmm5, %xmm0
    movsd %xmm0, 72(%rsp)
    
    # u+ = m~ / rho+
    movsd 80(%rsp), %xmm5
    divsd %xmm0, %xmm5
    movsd %xmm5, 80(%rsp)
    
    movsd 88(%rsp), %xmm6
    divsd %xmm0, %xmm6
    movsd %xmm6, 88(%rsp)
    
    movsd 96(%rsp), %xmm7
    divsd %xmm0, %xmm7
    movsd %xmm7, 96(%rsp)
    
    # q+ = max(smalle, E~ / rho+)
    movsd 104(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd 48(%rsp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, 104(%rsp)
    
    # k+ = 0.5 * |u+|^2
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    
    movsd 88(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 96(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    # Multiply by 0.5
    movabsq $0x3fe0000000000000, %r8
    movq %r8, 112(%rsp)
    movsd 112(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    
    # e+ = max(smalle, q+ - k+)
    movsd 104(%rsp), %xmm2
    subsd %xmm1, %xmm2
    movsd 48(%rsp), %xmm3
    maxsd %xmm3, %xmm2
    
    # Store results
    movsd 72(%rsp), %xmm0
    movsd 80(%rsp), %xmm1
    movsd 88(%rsp), %xmm3
    movsd 96(%rsp), %xmm4
    movsd 104(%rsp), %xmm5
    
    movsd %xmm0, 0(%rdx,%rax)
    movsd %xmm1, 8(%rdx,%rax)
    movsd %xmm3, 16(%rdx,%rax)
    movsd %xmm4, 24(%rdx,%rax)
    movsd %xmm5, 32(%rdx,%rax)
    movsd %xmm2, 40(%rdx,%rax)
    
    incl %r12d
    jmp .cell_loop
    
.cell_loop_end:
    addq $128, %rsp
    popq %r13
    popq %r12
    popq %rbx
    ret
