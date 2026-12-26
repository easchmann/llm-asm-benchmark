.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # System V AMD64 ABI arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A (double*)
    # %rcx = B (double*)
    
    # Check if tsteps > 0
    testq %rdi, %rdi
    jle .Ldone
    
    # Check if n >= 3 (need at least 3 elements)
    cmpq $3, %rsi
    jl .Ldone
    
    # Load constant 1/3 into xmm7 for division optimization
    movsd .Ldiv3(%rip), %xmm7
    
    # Initialize tsteps counter
    movq %rdi, %r8
    
    # Precompute n - 1 (loop boundary)
    movq %rsi, %r10
    decq %r10
    
.Ltstep_loop:
    # Phase 1: Update B from A
    # for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq $1, %r9  # i = 1
    
.Lloop1:
    cmpq %r10, %r9
    jge .Lloop1_done
    
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd -8(%rdx,%r9,8), %xmm0      # Load A[i-1]
    addsd 0(%rdx,%r9,8), %xmm0       # Add A[i]
    addsd 8(%rdx,%r9,8), %xmm0       # Add A[i+1]
    mulsd %xmm7, %xmm0               # Multiply by 1/3
    movsd %xmm0, 0(%rcx,%r9,8)       # Store to B[i]
    
    incq %r9
    jmp .Lloop1
    
.Lloop1_done:
    # Phase 2: Update A from B
    # for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq $1, %r9  # i = 1
    
.Lloop2:
    cmpq %r10, %r9
    jge .Lloop2_done
    
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd -8(%rcx,%r9,8), %xmm0      # Load B[i-1]
    addsd 0(%rcx,%r9,8), %xmm0       # Add B[i]
    addsd 8(%rcx,%r9,8), %xmm0       # Add B[i+1]
    mulsd %xmm7, %xmm0               # Multiply by 1/3
    movsd %xmm0, 0(%rdx,%r9,8)       # Store to A[i]
    
    incq %r9
    jmp .Lloop2
    
.Lloop2_done:
    # Decrement timestep counter and continue if not zero
    decq %r8
    jne .Ltstep_loop
    
.Ldone:
    ret

.section .rodata
.align 8
.Ldiv3:
    .double 0.3333333333333333
