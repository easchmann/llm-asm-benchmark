.text
.globl jacobi1d

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    movq %rdi, %r12         # r12 = tsteps
    movq %rsi, %r13         # r13 = n
    leaq -2(%rsi), %r10     # r10 = n - 2 (last valid i)
    
.timestep_loop:
    # Phase 1: Compute B[i] from A for i = 1 to n-2
    movq $1, %rax           # i = 1
    
.phase1_loop:
    cmpq %r10, %rax
    jg .phase1_done
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd -8(%rdx,%rax,8), %xmm0    # xmm0 = A[i-1]
    addsd (%rdx,%rax,8), %xmm0      # xmm0 += A[i]
    addsd 8(%rdx,%rax,8), %xmm0     # xmm0 += A[i+1]
    
    movsd .three(%rip), %xmm1
    divsd %xmm1, %xmm0              # xmm0 /= 3.0
    
    movsd %xmm0, (%rcx,%rax,8)      # B[i] = xmm0
    
    incq %rax
    jmp .phase1_loop
    
.phase1_done:
    
    # Phase 2: Compute A[i] from B for i = 1 to n-2
    movq $1, %rax           # i = 1
    
.phase2_loop:
    cmpq %r10, %rax
    jg .phase2_done
    
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd -8(%rcx,%rax,8), %xmm0    # xmm0 = B[i-1]
    addsd (%rcx,%rax,8), %xmm0      # xmm0 += B[i]
    addsd 8(%rcx,%rax,8), %xmm0     # xmm0 += B[i+1]
    
    movsd .three(%rip), %xmm1
    divsd %xmm1, %xmm0              # xmm0 /= 3.0
    
    movsd %xmm0, (%rdx,%rax,8)      # A[i] = xmm0
    
    incq %rax
    jmp .phase2_loop
    
.phase2_done:
    
    # Next timestep
    decq %r12
    jnz .timestep_loop
    
    popq %r13
    popq %r12
    ret

.section .rodata
.align 8
.three:
    .double 3.0
