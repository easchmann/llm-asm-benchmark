.globl spark_rkupdate

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp           # Allocate 256 bytes for local storage
    
    # Save parameters
    mov %rdi, -8(%rbp)              # n
    mov %rsi, -16(%rbp)             # s0
    mov %rdx, -24(%rbp)             # s
    mov %rcx, -32(%rbp)             # flux
    movsd %xmm0, -40(%rbp)          # dt
    movsd %xmm1, -48(%rbp)          # dx
    movsd %xmm2, -56(%rbp)          # c1
    movsd %xmm3, -64(%rbp)          # c2
    movsd %xmm4, -72(%rbp)          # c3
    movsd %xmm5, -80(%rbp)          # smalldens
    movsd %xmm6, -88(%rbp)          # smalle
    
    # Precompute 1/dx
    movq $0x3ff0000000000000, %rax   # 1.0 in bits
    movq %rax, %xmm0
    movsd -48(%rbp), %xmm1          # dx
    divsd %xmm1, %xmm0              # 1/dx
    movsd %xmm0, -96(%rbp)
    
    # Precompute 0.5
    movq $0x3fe0000000000000, %rax   # 0.5 in bits
    movq %rax, %xmm0
    movsd %xmm0, -104(%rbp)
    
    # Precompute theta = c3 * dt
    movsd -72(%rbp), %xmm0          # c3
    movsd -40(%rbp), %xmm1          # dt
    mulsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)
    
    xor %r8, %r8                    # i = 0
    
.loop_cells:
    cmp -8(%rbp), %r8
    jge .end_cells
    
    # Calculate byte offsets
    mov %r8, %r9
    imul $6, %r9
    shl $3, %r9                     # r9 = 48*i (offset for s0/s)
    
    mov %r8, %r10
    imul $5, %r10
    shl $3, %r10                    # r10 = 40*i (offset for left flux)
    
    mov %r8, %r11
    add $1, %r11
    imul $5, %r11
    shl $3, %r11                    # r11 = 40*(i+1) (offset for right flux)
    
    # Load U^0 from s0
    mov -16(%rbp), %rax             # s0
    movsd (%rax,%r9), %xmm0         # rho^0
    movsd 8(%rax,%r9), %xmm1        # vx^0
    movsd 16(%rax,%r9), %xmm2       # vy^0
    movsd 24(%rax,%r9), %xmm3       # vz^0
    movsd 32(%rax,%r9), %xmm4       # q^0
    
    # Compute c1*U^0
    movsd -56(%rbp), %xmm5          # c1
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6              # c1*rho^0
    
    movsd %xmm6, -120(%rbp)         # rho~
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, -128(%rbp)         # m_x~
    
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -136(%rbp)         # m_y~
    
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, -144(%rbp)         # m_z~
    
    movsd %xmm6, %xmm7
    mulsd %xmm4, %xmm7
    movsd %xmm7, -152(%rbp)         # E~
    
    # Add c2*U^s
    mov -24(%rbp), %rax             # s
    movsd -64(%rbp), %xmm5          # c2
    
    movsd (%rax,%r9), %xmm0         # rho^s
    movsd 8(%rax,%r9), %xmm1        # vx^s
    movsd 16(%rax,%r9), %xmm2       # vy^s
    movsd 24(%rax,%r9), %xmm3       # vz^s
    movsd 32(%rax,%r9), %xmm4       # q^s
    
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6              # c2*rho^s
    
    movsd -120(%rbp), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -120(%rbp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    movsd -128(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, -128(%rbp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd -136(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, -136(%rbp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd -144(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, -144(%rbp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm4, %xmm7
    movsd -152(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, -152(%rbp)
    
    # Apply flux divergence
    mov -32(%rbp), %rax
    movsd -96(%rbp), %xmm5          # 1/dx
    movsd -112(%rbp), %xmm6         # theta
    mulsd %xmm5, %xmm6              # theta/dx
    
    # Mass flux
    movsd (%rax,%r10), %xmm0
    movsd (%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd -120(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)
    
    # X-momentum flux
    movsd 8(%rax,%r10), %xmm0
    movsd 8(%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd -128(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)
    
    # Y-momentum flux
    movsd 16(%rax,%r10), %xmm0
    movsd 16(%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd -136(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -136(%rbp)
    
    # Z-momentum flux
    movsd 24(%rax,%r10), %xmm0
    movsd 24(%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd -144(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -144(%rbp)
    
    # Energy flux
    movsd 32(%rax,%r10), %xmm0
    movsd 32(%rax,%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd -152(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)
    
    # Recover primitives
    # rho+ = max(rho~, smalldens)
    movsd -120(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)
    
    # u+ = m~ / rho+
    movsd -128(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)
    
    movsd -136(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -136(%rbp)
    
    movsd -144(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -144(%rbp)
    
    # q+ = max(smalle, E~/rho+)
    movsd -152(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)
    
    # k+ = 0.5 * |u+|^2
    movsd -128(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)
    
    # e+ = max(smalle, q+ - k+)
    movsd -152(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)
    
    # Store result
    mov -24(%rbp), %rax
    movsd -120(%rbp), %xmm0
    movsd %xmm0, (%rax,%r9)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 8(%rax,%r9)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 16(%rax,%r9)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 24(%rax,%r9)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 32(%rax,%r9)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 40(%rax,%r9)
    
    add $1, %r8
    jmp .loop_cells
    
.end_cells:
    mov %rbp, %rsp
    pop %rbp
    ret
