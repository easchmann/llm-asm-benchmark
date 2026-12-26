.globl jacobi1d
.text
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = *A
    # rcx = *B
    
    # Check if tsteps <= 0
    test %rdi, %rdi
    jle .Ldone
    
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %rbx        # rbx = tsteps counter
    mov %rsi, %r12        # r12 = n
    mov %rdx, %r13        # r13 = A
    mov %rsi, %r14        # r14 = n-2
    sub $2, %r14
    
    # Compute 3.0 and store in xmm15
    movl $3, %eax
    cvtsi2sd %eax, %xmm15
    
.Ltsteps_loop:
    # First inner loop: for i from 1 to n-2, compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %r8           # i = 1
    
.Lfirst_loop:
    cmp %r8, %r14
    jl .Lsecond_loop      # if i > n-2, exit first loop
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%r13,%r8,8), %xmm0  # xmm0 = A[i-1]
    movsd (%r13,%r8,8), %xmm1    # xmm1 = A[i]
    movsd 8(%r13,%r8,8), %xmm2   # xmm2 = A[i+1]
    
    # Compute (A[i-1] + A[i] + A[i+1]) / 3
    addsd %xmm1, %xmm0   # xmm0 = A[i-1] + A[i]
    addsd %xmm2, %xmm0   # xmm0 = A[i-1] + A[i] + A[i+1]
    divsd %xmm15, %xmm0  # xmm0 = result / 3
    
    # Store in B[i]
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8
    jmp .Lfirst_loop
    
.Lsecond_loop:
    # Second inner loop: for i from 1 to n-2, compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %r8           # i = 1
    
.Lsecond_loop_body:
    cmp %r8, %r14
    jl .Lsecond_loop_end  # if i > n-2, exit second loop
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx,%r8,8), %xmm0  # xmm0 = B[i-1]
    movsd (%rcx,%r8,8), %xmm1    # xmm1 = B[i]
    movsd 8(%rcx,%r8,8), %xmm2   # xmm2 = B[i+1]
    
    # Compute (B[i-1] + B[i] + B[i+1]) / 3
    addsd %xmm1, %xmm0   # xmm0 = B[i-1] + B[i]
    addsd %xmm2, %xmm0   # xmm0 = B[i-1] + B[i] + B[i+1]
    divsd %xmm15, %xmm0  # xmm0 = result / 3
    
    # Store in A[i]
    movsd %xmm0, (%r13,%r8,8)
    
    inc %r8
    jmp .Lsecond_loop_body
    
.Lsecond_loop_end:
    dec %rbx              # decrement tsteps counter
    jg .Ltsteps_loop
    
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.Ldone:
    ret
