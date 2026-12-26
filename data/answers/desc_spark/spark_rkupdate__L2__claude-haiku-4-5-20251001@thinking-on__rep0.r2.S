.globl spark_rkupdate

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    
    # Save arguments on stack
    mov %rdi, -8(%rbp)      # n
    mov %rsi, -16(%rbp)     # s0
    mov %rdx, -24(%rbp)     # s
    mov %rcx, -32(%rbp)     # flux
    movsd %xmm0, -40(%rbp)  # dt
    movsd %xmm1, -48(%rbp)  # dx
    movsd %xmm2, -56(%rbp)  # c1
    movsd %xmm3, -64(%rbp)  # c2
    
    # Load stack arguments
    movsd 16(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)  # c3
    movsd 24(%rbp), %xmm0
    movsd %xmm0, -80(%rbp)  # smalldens
    movsd 32(%rbp), %xmm0
    movsd %xmm0, -88(%rbp)  # smalle
    
    # Preserve callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $80, %rsp
    
    # Precompute constants
    movsd -72(%rbp), %xmm0  # c3
    movsd -40(%rbp), %xmm1  # dt
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsp)     # theta
    
    mov $0x3ff0000000000000, %rax
    movq %rax, %xmm0
    movsd -48(%rbp), %xmm1  # dx
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)    # 1/dx
    
    mov $0x3fe0000000000000, %rax
    movq %rax, %xmm0
    movsd %xmm0, 16(%rsp)   # 0.5
    
    xor %r8, %r8            # i = 0
    
.loop_cells:
    cmp -8(%rbp), %r8
    jge .end_cells
    
    # Calculate byte offsets
    mov %r8, %r9
    imul $6, %r9
    shl $3, %r9             # 48*i bytes for s0/s
    
    mov %r8, %r10
    imul $5, %r10
    shl $3, %r10            # 40*i bytes for left flux
    
    mov %r8, %r11
    add $1, %r11
    imul $5, %r11
    shl $3, %r11            # 40*(i+1) bytes for right flux
    
    # Load U^0 and compute c1 * U^0
    mov -16(%rbp), %rax     # s0
    movsd -56(%rbp), %xmm5  # c1
    
    movsd (%rax,%r9), %xmm0       # rho^0
    movsd 8(%rax,%r9), %xmm1      # vx^0
    movsd 16(%rax,%r9), %xmm2     # vy^0
    movsd 24(%rax,%r9), %xmm3     # vz^0
    movsd 32(%rax,%r9), %xmm4     # q^0
    
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6     # c1*rho
    movsd %xmm6, 24(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7     # c1*rho*vx
    movsd %xmm7, 32(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7     # c1*rho*vy
    movsd %xmm7, 40(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7     # c1*rho*vz
    movsd %xmm7, 48(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm4, %xmm7     # c1*rho*q
    movsd %xmm7, 56(%rsp)
    
    # Add c2 * U^s
    mov -24(%rbp), %rax     # s
    movsd -64(%rbp), %xmm5  # c2
    
    movsd (%rax,%r9), %xmm0       # rho^s
    movsd 8(%rax,%r9), %xmm1      # vx^s
    movsd 16(%rax,%r9), %xmm2     # vy^s
    movsd 24(%rax,%r9), %xmm3     # vz^s
    movsd 32(%rax,%r9), %xmm4     # q^s
    
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6     # c2*rho^s
    movsd 24(%rsp), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, 24(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7     # c2*rho^s*vx
    movsd 32(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, 32(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7     # c2*rho^s*vy
    movsd 40(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, 40(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7     # c2*rho^s*vz
    movsd 48(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, 48(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm4, %xmm7     # c2*rho^s*q
    movsd 56(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, 56(%rsp)
    
    # Apply flux: U -= theta/dx * (F^+ - F^-)
    mov -32(%rbp), %rax
    movsd 8(%rsp), %xmm5    # 1/dx
    movsd (%rsp), %xmm6     # theta
    mulsd %xmm5, %xmm6      # theta/dx
    
    # Mass flux
    movsd (%rax,%r10), %xmm0
    movsd (%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd 24(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 24(%rsp)
    
    # X-momentum flux
    movsd 8(%rax,%r10), %xmm0
    movsd 8(%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd 32(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)
    
    # Y-momentum flux
    movsd 16(%rax,%r10), %xmm0
    movsd 16(%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd 40(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)
    
    # Z-momentum flux
    movsd 24(%rax,%r10), %xmm0
    movsd 24(%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd 48(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)
    
    # Energy flux
    movsd 32(%rax,%r10), %xmm0
    movsd 32(%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd 56(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)
    
    # Recover primitives
    # rho+ = max(rho~, smalldens)
    movsd 24(%rsp), %xmm0
    movsd -80(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 24(%rsp)
    
    # u+ = m~ / rho+
    movsd 32(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)
    
    movsd 40(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)
    
    movsd 48(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)
    
    # q+ = E~ / rho+
    movsd 56(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)
    
    # k+ = 0.5 * |u+|^2
    movsd 32(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    
    movsd 40(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 48(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)
    
    # e+ = max(smalle, q+ - k+)
    movsd 56(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)
    
    # q+ = max(smalle, q+)
    movsd 56(%rsp), %xmm0
    movsd -88(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)
    
    # Store result
    mov -24(%rbp), %rax
    movsd 24(%rsp), %xmm0
    movsd %xmm0, (%rax,%r9)
    
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 8(%rax,%r9)
    
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 16(%rax,%r9)
    
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 24(%rax,%r9)
    
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 32(%rax,%r9)
    
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 40(%rax,%r9)
    
    add $1, %r8
    jmp .loop_cells
    
.end_cells:
    add $80, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
