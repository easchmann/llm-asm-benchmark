.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps or n is valid
    test %rdi, %rdi
    jz .done
    cmp $3, %rsi
    jl .done
    
    # Calculate n-2 for the loop bounds
    mov %rsi, %r10
    sub $2, %r10  # r10 = n-2
    
    # Outer loop: for each time step
    xor %r8, %r8  # r8 = time step counter
    
.time_step_loop:
    cmp %r8, %rdi
    jle .done
    
    # First phase: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2]
    mov $1, %r9  # r9 = index i
    
.b_loop:
    cmp %r9, %r10
    jl .b_done  # if i > n-2, done
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx,%r9,8), %xmm0  # xmm0 = A[i-1]
    movsd (%rdx,%r9,8), %xmm1    # xmm1 = A[i]
    movsd 8(%rdx,%r9,8), %xmm2   # xmm2 = A[i+1]
    
    # Compute (A[i-1] + A[i] + A[i+1]) / 3
    addsd %xmm1, %xmm0           # xmm0 = A[i-1] + A[i]
    addsd %xmm2, %xmm0           # xmm0 = A[i-1] + A[i] + A[i+1]
    mulsd .LC0(%rip), %xmm0      # xmm0 *= 1/3
    movsd %xmm0, (%rcx,%r9,8)    # B[i] = xmm0
    
    inc %r9
    jmp .b_loop
    
.b_done:
    # Second phase: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
    mov $1, %r9  # r9 = index i
    
.a_loop:
    cmp %r9, %r10
    jl .a_done
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx,%r9,8), %xmm0  # xmm0 = B[i-1]
    movsd (%rcx,%r9,8), %xmm1    # xmm1 = B[i]
    movsd 8(%rcx,%r9,8), %xmm2   # xmm2 = B[i+1]
    
    # Compute (B[i-1] + B[i] + B[i+1]) / 3
    addsd %xmm1, %xmm0           # xmm0 = B[i-1] + B[i]
    addsd %xmm2, %xmm0           # xmm0 = B[i-1] + B[i] + B[i+1]
    mulsd .LC0(%rip), %xmm0      # xmm0 *= 1/3
    movsd %xmm0, (%rdx,%r9,8)    # A[i] = xmm0
    
    inc %r9
    jmp .a_loop
    
.a_done:
    inc %r8
    jmp .time_step_loop
    
.done:
    ret

.section .rodata
.align 8
.LC0:
    .double 0.3333333333333333
