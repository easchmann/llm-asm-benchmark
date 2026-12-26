.section .data
.align 8
three_const: .double 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = *A
    # rcx = *B
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # r12 = tsteps, r13 = n
    mov %rdi, %r12
    mov %rsi, %r13
    
    # Load 3.0 into xmm7
    lea three_const(%rip), %r14
    movsd (%r14), %xmm7
    
    # Check bounds
    test %r12, %r12
    jz .exit
    cmp $3, %r13
    jl .exit
    
.timestep_loop:
    # Phase 1: Compute B from A
    mov $1, %rbx       # i = 1
    mov %r13, %rax
    dec %rax           # rax = n-1
    
.phase1_loop:
    cmp %rbx, %rax     # Compare i with n-1
    jl .phase1_done
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd -8(%rdx,%rbx,8), %xmm0   # A[i-1]
    addsd (%rdx,%rbx,8), %xmm0     # A[i-1] + A[i]
    addsd 8(%rdx,%rbx,8), %xmm0    # + A[i+1]
    divsd %xmm7, %xmm0
    
    movsd %xmm0, (%rcx,%rbx,8)     # B[i]
    
    inc %rbx
    jmp .phase1_loop
    
.phase1_done:
    # Phase 2: Compute A from B
    mov $1, %rbx       # i = 1
    mov %r13, %rax
    dec %rax           # rax = n-1
    
.phase2_loop:
    cmp %rbx, %rax     # Compare i with n-1
    jl .phase2_done
    
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd -8(%rcx,%rbx,8), %xmm0   # B[i-1]
    addsd (%rcx,%rbx,8), %xmm0     # B[i-1] + B[i]
    addsd 8(%rcx,%rbx,8), %xmm0    # + B[i+1]
    divsd %xmm7, %xmm0
    
    movsd %xmm0, (%rdx,%rbx,8)     # A[i]
    
    inc %rbx
    jmp .phase2_loop
    
.phase2_done:
    dec %r12
    jnz .timestep_loop
    
.exit:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size jacobi1d, .-jacobi1d
