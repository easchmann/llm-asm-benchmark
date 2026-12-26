.globl cholesky
cholesky:
    # rdi = n (matrix dimension)
    # rsi = A (pointer to matrix A, stored row-major)
    
    # Handle edge case: n <= 0
    test %rdi, %rdi
    jle .L_return_zero_no_push
    
    # Set up stack frame and save callee-saved register
    push %rbp
    mov %rsp, %rbp
    push %r12
    
    # r12 = n (save n for later use)
    # r8 = k (outer loop index)
    # r9 = j (middle loop index)
    # r10 = i (inner loop index)
    
    mov %rdi, %r12
    xor %r8, %r8  # k = 0
    
.L_outer_loop:
    # Check if k < n
    cmp %r8, %r12
    jle .L_return_zero
    
    # Calculate offset for A[k,k] = A[k*n + k]
    mov %r8, %rax
    imul %r12, %rax  # rax = k*n
    add %r8, %rax    # rax = k*n + k
    shl $3, %rax     # rax = (k*n + k) * 8 (convert to byte offset)
    
    # Load A[k,k]
    movsd (%rsi, %rax), %xmm0
    
    # Compute sum of A[k,i]^2 for i=0 to k-1
    xor %r10, %r10  # i = 0
    xorpd %xmm1, %xmm1  # sum = 0
    
.L_sum_diag:
    cmp %r10, %r8   # i < k?
    jle .L_sum_diag_end
    
    # Load A[k,i]
    mov %r8, %rax
    imul %r12, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm2
    
    # Add A[k,i]^2 to sum
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .L_sum_diag
    
.L_sum_diag_end:
    # A[k,k] = A[k,k] - sum
    subsd %xmm1, %xmm0
    
    # Check if A[k,k] <= 0 (not positive definite)
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .L_not_positive_definite
    
    # A[k,k] = sqrt(A[k,k])
    sqrtsd %xmm0, %xmm0
    
    # Store updated A[k,k]
    mov %r8, %rax
    imul %r12, %rax
    add %r8, %rax
    shl $3, %rax
    movsd %xmm0, (%rsi, %rax)
    
    # Process elements below diagonal: j from k+1 to n-1
    mov %r8, %r9
    inc %r9  # j = k+1
    
.L_middle_loop:
    cmp %r9, %r12   # j < n?
    jle .L_next_k
    
    # Load A[j,k]
    mov %r9, %rax
    imul %r12, %rax
    add %r8, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm0
    
    # Compute sum of A[j,i]*A[k,i] for i=0 to k-1
    xor %r10, %r10
    xorpd %xmm1, %xmm1
    
.L_sum_off_diag:
    cmp %r10, %r8   # i < k?
    jle .L_sum_off_diag_end
    
    # Load A[j,i]
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm2
    
    # Load A[k,i]
    mov %r8, %rax
    imul %r12, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm3
    
    # Add A[j,i]*A[k,i] to sum
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .L_sum_off_diag
    
.L_sum_off_diag_end:
    # A[j,k] = A[j,k] - sum
    subsd %xmm1, %xmm0
    
    # Load A[k,k]
    mov %r8, %rax
    imul %r12, %rax
    add %r8, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm2
    
    # A[j,k] = (A[j,k] - sum) / A[k,k]
    divsd %xmm2, %xmm0
    
    # Store updated A[j,k]
    mov %r9, %rax
    imul %r12, %rax
    add %r8, %rax
    shl $3, %rax
    movsd %xmm0, (%rsi, %rax)
    
    inc %r9
    jmp .L_middle_loop
    
.L_next_k:
    inc %r8
    jmp .L_outer_loop
    
.L_not_positive_definite:
    # Return k+1 (1-indexed position where decomposition failed)
    mov %r8, %rax
    inc %rax
    pop %r12
    pop %rbp
    ret
    
.L_return_zero:
    # Successful decomposition, return 0
    xor %rax, %rax
    pop %r12
    pop %rbp
    ret
    
.L_return_zero_no_push:
    # Return 0 without stack cleanup (n <= 0)
    xor %rax, %rax
    ret
