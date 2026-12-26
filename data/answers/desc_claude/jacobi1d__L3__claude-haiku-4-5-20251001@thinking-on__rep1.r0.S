.text
.globl jacobi1d
jacobi1d:
    # Arguments per System V AMD64 ABI:
    # %rdi = tsteps (number of iterations)
    # %rsi = n (array size)
    # %rdx = A (pointer to array A)
    # %rcx = B (pointer to array B)
    
    testq %rdi, %rdi
    jle done
    
    movq %rdi, %r8       # r8 = tsteps counter
    movq %rsi, %r10
    decq %r10            # r10 = n - 1 (loop bound)
    
    # Load constant 1/3 for averaging
    movsd one_third(%rip), %xmm15
    
timestep_loop:
    # Phase 1: Update B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    movq $1, %r9
    
loop_b:
    cmpq %r10, %r9
    jge loop_b_done
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx,%r9,8), %xmm0
    movsd (%rdx,%r9,8), %xmm1
    movsd 8(%rdx,%r9,8), %xmm2
    
    # Compute sum and multiply by 1/3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm15, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%rcx,%r9,8)
    
    incq %r9
    jmp loop_b
    
loop_b_done:
    # Phase 2: Update A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    movq $1, %r9
    
loop_a:
    cmpq %r10, %r9
    jge loop_a_done
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx,%r9,8), %xmm0
    movsd (%rcx,%r9,8), %xmm1
    movsd 8(%rcx,%r9,8), %xmm2
    
    # Compute sum and multiply by 1/3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm15, %xmm0
    
    # Store to A[i]
    movsd %xmm0, (%rdx,%r9,8)
    
    incq %r9
    jmp loop_a
    
loop_a_done:
    decq %r8
    jnz timestep_loop
    
done:
    ret

.data
one_third: .double 0.3333333333333333
