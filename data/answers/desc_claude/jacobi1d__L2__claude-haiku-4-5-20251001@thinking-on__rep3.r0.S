.text
.globl jacobi1d

jacobi1d:
    # rdi = tsteps
    # rsi = n  
    # rdx = A (pointer to array of doubles)
    # rcx = B (pointer to array of doubles)
    
    # Check inputs
    testq %rdi, %rdi
    jz .exit
    testq %rsi, %rsi
    jz .exit
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Store arguments in callee-saved registers
    movq %rdi, %r12     # r12 = tsteps
    movq %rsi, %r13     # r13 = n
    movq %rsi, %r14
    decq %r14           # r14 = n - 1
    
    # Load the constant 1/3
    movsd one_third(%rip), %xmm14
    
.time_loop:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2]
    movq $1, %r8
    
.phase1_loop:
    cmpq %r14, %r8
    jge .phase1_done
    
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd -8(%rdx, %r8, 8), %xmm0  # A[i-1]
    addsd (%rdx, %r8, 8), %xmm0     # + A[i]
    addsd 8(%rdx, %r8, 8), %xmm0    # + A[i+1]
    mulsd %xmm14, %xmm0             # * (1/3)
    movsd %xmm0, (%rcx, %r8, 8)     # B[i]
    
    incq %r8
    jmp .phase1_loop
    
.phase1_done:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
    movq $1, %r8
    
.phase2_loop:
    cmpq %r14, %r8
    jge .phase2_done
    
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd -8(%rcx, %r8, 8), %xmm0  # B[i-1]
    addsd (%rcx, %r8, 8), %xmm0     # + B[i]
    addsd 8(%rcx, %r8, 8), %xmm0    # + B[i+1]
    mulsd %xmm14, %xmm0             # * (1/3)
    movsd %xmm0, (%rdx, %r8, 8)     # A[i]
    
    incq %r8
    jmp .phase2_loop
    
.phase2_done:
    decq %r12
    jnz .time_loop
    
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
.exit:
    ret

.data
.align 8
one_third:
    .double 0.3333333333333333
