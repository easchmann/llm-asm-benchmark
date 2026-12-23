.section .rodata
.align 8
one_const: .double 1.0
half_const: .double 0.5

.section .text
.globl spark_rkupdate
.align 16

spark_rkupdate:
    # Arguments (System V AMD64):
    # edi = n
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
    
    pushq %rbp
    movq %rsp, %rbp
    subq $160, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movl %edi, %r12d
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    
    # Save FP arguments to stack
    movsd %xmm0, 0(%rsp)   # dt
    movsd %xmm1, 8(%rsp)   # dx
    movsd %xmm2, 16(%rsp)  # c1
    movsd %xmm3, 24(%rsp)  # c2
    movsd %xmm4, 32(%rsp)  # c3
    movsd %xmm5, 40(%rsp)  # smalldens
    movsd %xmm6, 48(%rsp)  # smalle
    
    # Precompute theta = c3 * dt
    mulsd 0(%rsp), %xmm4
    movsd %xmm4, 56(%rsp)
    
    # Precompute 1/dx
    movsd one_const(%rip), %xmm7
    movsd 8(%rsp), %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, 64(%rsp)
    
    xorl %ebx, %ebx
    
.loop:
    cmpl %r12d, %ebx
    jge .exit
    
    # Calculate offsets: s0[6*i] and s[6*i] use 48*i bytes
    # flux[5*i] uses 40*i bytes
    movq %rbx, %r8
    imulq $48, %r8
    movq %rbx, %r9
    imulq $40, %r9
    leaq 40(%r9), %r10
    
    # === Load and compute U^0 = (rho^0, rho^0*vx^0, rho^0*vy^0, rho^0*vz^0, rho^0*q^0) ===
    movsd (%r13, %r8), %xmm0
    movsd %xmm0, %xmm7
    movsd %xmm0, 72(%rsp)
    
    movsd 8(%r13, %r8), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 80(%rsp)
    
    movsd 16(%r13, %r8), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 88(%rsp)
    
    movsd 24(%r13, %r8), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 96(%rsp)
    
    movsd 32(%r13, %r8), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 104(%rsp)
    
    # === Load and compute U^s ===
    movsd (%r14, %r8), %xmm0
    movsd %xmm0, %xmm7
    movsd %xmm0, 112(%rsp)
    
    movsd 8(%r14, %r8), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 120(%rsp)
    
    movsd 16(%r14, %r8), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 128(%rsp)
    
    movsd 24(%r14, %r8), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 136(%rsp)
    
    movsd 32(%r14, %r8), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 144(%rsp)
    
    # === Compute U = c1*U^0 + c2*U^s - theta*DF for each component ===
    movsd 16(%rsp), %xmm0  # c1
    movsd 24(%rsp), %xmm1  # c2
    movsd 56(%rsp), %xmm2  # theta
    movsd 64(%rsp), %xmm7  # 1/dx
    
    # U[0]
    movsd (%r15, %r10), %xmm3
    subsd (%r15, %r9), %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm0, %xmm4
    mulsd 72(%rsp), %xmm4
    movsd %xmm1, %xmm5
    mulsd 112(%rsp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm4, 72(%rsp)
    
    # U[1]
    movsd 8(%r15, %r10), %xmm3
    subsd 8(%r15, %r9), %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm0, %xmm4
    mulsd 80(%rsp), %xmm4
    movsd %xmm1, %xmm5
    mulsd 120(%rsp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm4, 80(%rsp)
    
    # U[2]
    movsd 16(%r15, %r10), %xmm3
    subsd 16(%r15, %r9), %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm0, %xmm4
    mulsd 88(%rsp), %xmm4
    movsd %xmm1, %xmm5
    mulsd 128(%rsp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm4, 88(%rsp)
    
    # U[3]
    movsd 24(%r15, %r10), %xmm3
    subsd 24(%r15, %r9), %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm0, %xmm4
    mulsd 96(%rsp), %xmm4
    movsd %xmm1, %xmm5
    mulsd 136(%rsp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm4, 96(%rsp)
    
    # U[4]
    movsd 32(%r15, %r10), %xmm3
    subsd 32(%r15, %r9), %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm0, %xmm4
    mulsd 104(%rsp), %xmm4
    movsd %xmm1, %xmm5
    mulsd 144(%rsp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm4, 104(%rsp)
    
    # === Extract and update state ===
    movsd 72(%rsp), %xmm0   # rho~
    movsd 80(%rsp), %xmm1   # m~_x
    movsd 88(%rsp), %xmm2   # m~_y
    movsd 96(%rsp), %xmm3   # m~_z
    movsd 104(%rsp), %xmm4  # E~
    
    # rho+ = max(rho~, smalldens)
    movsd 40(%rsp), %xmm5
    maxsd %xmm5, %xmm0
    
    # u+ = m~ / rho+
    divsd %xmm0, %xmm1
    divsd %xmm0, %xmm2
    divsd %xmm0, %xmm3
    
    # q+ = max(E~ / rho+, smalle)
    movsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    movsd 48(%rsp), %xmm6
    maxsd %xmm6, %xmm5
    
    # k+ = 0.5 * |u+|^2
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    movsd half_const(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    # e+ = max(q+ - k+, smalle)
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    maxsd %xmm6, %xmm8
    
    # Store s[6*i:6*i+6] = (rho+, u+_x, u+_y, u+_z, q+, e+)
    movsd %xmm0, (%r14, %r8)
    movsd %xmm1, 8(%r14, %r8)
    movsd %xmm2, 16(%r14, %r8)
    movsd %xmm3, 24(%r14, %r8)
    movsd %xmm5, 32(%r14, %r8)
    movsd %xmm8, 40(%r14, %r8)
    
    incl %ebx
    jmp .loop
    
.exit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $160, %rsp
    popq %rbp
    ret
