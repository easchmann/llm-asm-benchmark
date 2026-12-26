.globl cholesky
cholesky:
    # Arguments:
    # rdi = n
    # rsi = pointer to A (double matrix, row-major)
    # Return: rax = 0 on success, k+1 on failure at step k
    
    push %r12               # Save callee-saved register
    
    test %rdi, %rdi
    jz .L_error_zero
    
    xor %r8, %r8            # k = 0
    
.L_loop_k:
    cmp %rdi, %r8
    jge .L_success
    
    # Compute address of A[k][0] (first element of row k)
    mov %r8, %r9
    imul %rdi, %r9          # r9 = k*n
    lea (%rsi, %r9, 8), %r9 # r9 = &A[k][0]
    
    # Load A[k][k]
    movsd (%r9, %r8, 8), %xmm0
    
    # Subtract sum of A[k][j]^2 for j < k
    xor %r10, %r10
    xorpd %xmm1, %xmm1      # accumulator = 0.0
    
.L_sum_k:
    cmp %r8, %r10
    jge .L_sum_k_done
    
    movsd (%r9, %r10, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .L_sum_k
    
.L_sum_k_done:
    subsd %xmm1, %xmm0
    
    # Check if diagonal element is positive
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .L_error_k
    
    # A[k][k] = sqrt(A[k][k])
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r9, %r8, 8)
    
    # Process rows i > k
    mov %r8, %r10
    inc %r10                # i = k+1
    
.L_loop_i:
    cmp %rdi, %r10
    jge .L_loop_i_done
    
    # Compute address of A[i][0] (first element of row i)
    mov %r10, %r11
    imul %rdi, %r11         # r11 = i*n
    lea (%rsi, %r11, 8), %r11 # r11 = &A[i][0]
    
    # Load A[i][k]
    movsd (%r11, %r8, 8), %xmm0
    
    # Subtract sum of A[i][j] * A[k][j] for j < k
    xor %r12, %r12
    xorpd %xmm1, %xmm1      # accumulator = 0.0
    
.L_sum_i:
    cmp %r8, %r12
    jge .L_sum_i_done
    
    movsd (%r11, %r12, 8), %xmm2  # xmm2 = A[i][j]
    movsd (%r9, %r12, 8), %xmm3   # xmm3 = A[k][j]
    mulsd %xmm2, %xmm3            # xmm3 = A[i][j] * A[k][j]
    addsd %xmm3, %xmm1            # accumulator += product
    
    inc %r12
    jmp .L_sum_i
    
.L_sum_i_done:
    subsd %xmm1, %xmm0
    
    # Divide by A[k][k]
    movsd (%r9, %r8, 8), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r11, %r8, 8)
    
    inc %r10
    jmp .L_loop_i
    
.L_loop_i_done:
    inc %r8
    jmp .L_loop_k
    
.L_success:
    xor %rax, %rax
    pop %r12
    ret
    
.L_error_k:
    mov %r8, %rax
    inc %rax
    pop %r12
    ret
    
.L_error_zero:
    mov $1, %rax
    pop %r12
    ret
