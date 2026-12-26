.section .rodata
.align 8
const_0_5:
    .double 0.5

.text
.globl spark_rkupdate

spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    subq $0x140, %rsp
    
    # Save FP arguments
    movsd %xmm0, -0x20(%rbp)    # dt
    movsd %xmm1, -0x28(%rbp)    # dx
    movsd %xmm2, -0x30(%rbp)    # c1
    movsd %xmm3, -0x38(%rbp)    # c2
    movsd %xmm4, -0x40(%rbp)    # c3
    movsd %xmm5, -0x48(%rbp)    # smalldens
    movsd %xmm6, -0x50(%rbp)    # smalle
    
    # Precompute -c3*dt/dx
    movsd -0x20(%rbp), %xmm7    # load dt
    movsd -0x28(%rbp), %xmm8    # load dx
    divsd %xmm8, %xmm7          # xmm7 = dt / dx
    movsd -0x40(%rbp), %xmm8    # load c3
    xorpd %xmm9, %xmm9          # xmm9 = 0.0
    subsd %xmm7, %xmm9          # xmm9 = -(dt/dx)
    mulsd %xmm8, %xmm9          # xmm9 = c3 * (-(dt/dx))
    movsd %xmm9, -0x58(%rbp)    # store -c3*dt/dx
    
    testq %rdi, %rdi
    jz .Lend
    
    xorq %r12, %r12
    movsd const_0_5(%rip), %xmm10
    
.Lloop:
    cmpq %rdi, %r12
    jge .Lend
    
    movq %r12, %rax
    imulq $48, %rax             # i * 48 (6 doubles per cell)
    movq %r12, %rbx
    imulq $40, %rbx             # flux index = i * 40 (5 doubles per face)
    
    # Load s0[i]
    movsd (%rsi, %rax), %xmm0
    movsd 8(%rsi, %rax), %xmm1
    movsd 16(%rsi, %rax), %xmm2
    movsd 24(%rsi, %rax), %xmm3
    movsd 32(%rsi, %rax), %xmm4
    
    movsd %xmm0, -0x60(%rbp)
    movsd %xmm1, -0x68(%rbp)
    movsd %xmm2, -0x70(%rbp)
    movsd %xmm3, -0x78(%rbp)
    movsd %xmm4, -0x80(%rbp)
    
    # Load s[i]
    movsd (%rdx, %rax), %xmm5
    movsd 8(%rdx, %rax), %xmm6
    movsd 16(%rdx, %rax), %xmm7
    movsd 24(%rdx, %rax), %xmm8
    movsd 32(%rdx, %rax), %xmm9
    
    movsd %xmm5, -0x88(%rbp)
    movsd %xmm6, -0x90(%rbp)
    movsd %xmm7, -0x98(%rbp)
    movsd %xmm8, -0xa0(%rbp)
    movsd %xmm9, -0xa8(%rbp)
    
    # Compute W[0]
    movsd -0x60(%rbp), %xmm0
    mulsd -0x30(%rbp), %xmm0
    movsd -0x88(%rbp), %xmm1
    mulsd -0x38(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd (%rcx, %rbx), %xmm2
    movsd 40(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd -0x58(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -0xb0(%rbp)
    
    # Compute W[1]
    movsd -0x60(%rbp), %xmm0
    mulsd -0x68(%rbp), %xmm0
    mulsd -0x30(%rbp), %xmm0
    movsd -0x88(%rbp), %xmm1
    mulsd -0x90(%rbp), %xmm1
    mulsd -0x38(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rcx, %rbx), %xmm2
    movsd 48(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd -0x58(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -0xb8(%rbp)
    
    # Compute W[2]
    movsd -0x60(%rbp), %xmm0
    mulsd -0x70(%rbp), %xmm0
    mulsd -0x30(%rbp), %xmm0
    movsd -0x88(%rbp), %xmm1
    mulsd -0x98(%rbp), %xmm1
    mulsd -0x38(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%rcx, %rbx), %xmm2
    movsd 56(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd -0x58(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -0xc0(%rbp)
    
    # Compute W[3]
    movsd -0x60(%rbp), %xmm0
    mulsd -0x78(%rbp), %xmm0
    mulsd -0x30(%rbp), %xmm0
    movsd -0x88(%rbp), %xmm1
    mulsd -0xa0(%rbp), %xmm1
    mulsd -0x38(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rcx, %rbx), %xmm2
    movsd 64(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd -0x58(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -0xc8(%rbp)
    
    # Compute W[4]
    movsd -0x60(%rbp), %xmm0
    mulsd -0x80(%rbp), %xmm0
    mulsd -0x30(%rbp), %xmm0
    movsd -0x88(%rbp), %xmm1
    mulsd -0xa8(%rbp), %xmm1
    mulsd -0x38(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rcx, %rbx), %xmm2
    movsd 72(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd -0x58(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -0xd0(%rbp)
    
    # Compute rho' = max(W[0], smalldens)
    movsd -0xb0(%rbp), %xmm0
    movsd -0x48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, %xmm11
    
    # Compute velocities
    movsd -0xb8(%rbp), %xmm1
    divsd %xmm11, %xmm1
    movsd %xmm1, %xmm12
    
    movsd -0xc0(%rbp), %xmm1
    divsd %xmm11, %xmm1
    movsd %xmm1, %xmm13
    
    movsd -0xc8(%rbp), %xmm1
    divsd %xmm11, %xmm1
    movsd %xmm1, %xmm14
    
    # Compute E' = max(W[4]/rho', smalle)
    movsd -0xd0(%rbp), %xmm1
    divsd %xmm11, %xmm1
    movsd -0x50(%rbp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, %xmm15
    
    # Compute e'
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm13, %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    
    movsd %xmm15, %xmm1
    subsd %xmm0, %xmm1
    
    movsd -0x50(%rbp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, %xmm9
    
    # Store results
    movsd %xmm11, (%rdx, %rax)
    movsd %xmm12, 8(%rdx, %rax)
    movsd %xmm13, 16(%rdx, %rax)
    movsd %xmm14, 24(%rdx, %rax)
    movsd %xmm15, 32(%rdx, %rax)
    movsd %xmm9, 40(%rdx, %rax)
    
    incq %r12
    jmp .Lloop
    
.Lend:
    addq $0x140, %rsp
    popq %r12
    popq %rbx
    popq %rbp
    ret
