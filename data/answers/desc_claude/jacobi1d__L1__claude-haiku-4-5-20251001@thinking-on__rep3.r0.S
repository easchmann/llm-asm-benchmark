.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    # Precompute 3.0 for division
    movsd .LC0(%rip), %xmm6  # xmm6 = 3.0
    
    # Calculate n-2 for the loop bound
    mov %r13, %r10
    sub $2, %r10        # r10 = n-2
    
    # Outer loop: for t = 0 to tsteps-1
    xor %r8d, %r8d      # t = 0
    
.outer_loop:
    cmp %r12d, %r8d
    jge .done
    
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %r9d        # i = 1
    
.loop_b:
    cmp %r10d, %r9d
    jg .loop_b_done
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%r14, %r9, 8), %xmm0    # A[i-1]
    movsd (%r14, %r9, 8), %xmm1      # A[i]
    movsd 8(%r14, %r9, 8), %xmm2     # A[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm6, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%r15, %r9, 8)
    
    inc %r9d
    jmp .loop_b
    
.loop_b_done:
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %r9d        # i = 1
    
.loop_a:
    cmp %r10d, %r9d
    jg .loop_a_done
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%r15, %r9, 8), %xmm0    # B[i-1]
    movsd (%r15, %r9, 8), %xmm1      # B[i]
    movsd 8(%r15, %r9, 8), %xmm2     # B[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm6, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%r14, %r9, 8)
    
    inc %r9d
    jmp .loop_a
    
.loop_a_done:
    inc %r8d
    jmp .outer_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
    
.section .rodata
.LC0:
    .double 3.0
