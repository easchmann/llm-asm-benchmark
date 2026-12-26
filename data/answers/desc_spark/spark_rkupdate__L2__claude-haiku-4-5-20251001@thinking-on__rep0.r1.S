.globl spark_rkupdate

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    
    # Save arguments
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
    
    push %rbx
    push %r12
    sub $80, %rsp
    
    # Precompute constants on stack
    # theta = c3 * dt
    movsd -72(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsp)     # theta at (%rsp)
    
    # 1/dx - load 1.0 by bit pattern and divide by dx
    mov $0x3ff0000000000000, %rax
    movq %rax, %xmm0
    movsd -48(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)    # 1/dx at 8(%rsp)
    
    # 0.5 for kinetic energy - load by bit pattern
    mov $0x3fe0000000000000, %rax
    movq %rax, %xmm0
    movsd %xmm0, 16(%rsp)   # 0.5 at 16(%rsp)
    
    xor %r8, %r8            # i = 0
    
.loop_cells:
    cmp -8(%rbp), %r8       # i < n?
    jge .end_cells
    
    # Calculate byte offsets
    mov %r8, %r9
    imul $6, %r9            # 6*i
    mov %r9, %r10
    shl $3, %r10            # 48*i bytes
    
    mov %r8, %r11
    imul $5, %r11           # 5*i
    mov %r11, %r12
    shl $3, %r12            # 40*i bytes
    
    mov %r8, %r13
    add $1, %r13
    imul $5, %r13           # 5*(i+1)
    mov %r13, %r14
    shl $3, %r14            # 40*(i+1) bytes
    
    # Load U^0 from s0 and multiply by c1
    mov -16(%rbp), %rax
    movsd -56(%rbp), %xmm5  # c1
    
    movsd (%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 24(%rsp)
    
    movsd 8(%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rsp)
    
    movsd 16(%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 40(%rsp)
    
    movsd 24(%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 48(%rsp)
    
    movsd 32(%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 56(%rsp)
    
    # Add c2 * U^s
    mov -24(%rbp), %rax
    movsd -64(%rbp), %xmm5  # c2
    
    movsd (%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    addsd 24(%rsp), %xmm0
    movsd %xmm0, 24(%rsp)
    
    movsd 8(%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)
    
    movsd 16(%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 40(%rsp)
    
    movsd 24(%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    
    movsd 32(%rax,%r10), %xmm0
    mulsd %xmm5, %xmm0
    addsd 56(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)
    
    # Apply flux differences: subtract theta/dx * (F^+ - F^-)
    mov -32(%rbp), %rax
    movsd 8(%rsp), %xmm5    # 1/dx
    movsd (%rsp), %xmm6     # theta
    mulsd %xmm5, %xmm6      # theta/dx
    
    # Flux component 0 (mass)
    movsd (%rax,%r12), %xmm0
    movsd (%rax,%r14), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd 24(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 24(%rsp)
    
    # Flux component 1 (x-momentum)
    movsd 8(%rax,%r12), %xmm0
    movsd 8(%rax,%r14), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd 32(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)
    
    # Flux component 2 (y-momentum)
    movsd 16(%rax,%r12), %xmm0
    movsd 16(%rax,%r14), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd 40(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)
    
    # Flux component 3 (z-momentum)
    movsd 24(%rax,%r12), %xmm0
    movsd 24(%rax,%r14), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd 48(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)
    
    # Flux component 4 (energy)
    movsd 32(%rax,%r12), %xmm0
    movsd 32(%rax,%r14), %xmm1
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
    
    # k+ = 0.5 * (u_x+^2 + u_y+^2 + u_z+^2)
    movsd 32(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    
    movsd 40(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 48(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 16(%rsp), %xmm1   # 0.5
    mulsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)   # k+
    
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
    
    # Store result to s[6*i:6*i+6]
    mov -24(%rbp), %rax
    movsd 24(%rsp), %xmm0
    movsd %xmm0, (%rax,%r10)
    
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 8(%rax,%r10)
    
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 16(%rax,%r10)
    
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 24(%rax,%r10)
    
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 32(%rax,%r10)
    
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 40(%rax,%r10)
    
    add $1, %r8
    jmp .loop_cells
    
.end_cells:
    add $80, %rsp
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
