.globl gesummv
gesummv:
    # void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    push %r12
    push %r13
    
    xor %r10, %r10                  # i = 0
    
.loop_i:
    cmp %r10, %rdi
    jge .done
    
    # Initialize accumulators for this row
    xorpd %xmm2, %xmm2              # sum_a = 0.0
    xorpd %xmm3, %xmm3              # sum_b = 0.0
    
    # Compute base offset i*n and addresses for row i
    mov %r10, %rax
    imul %rdi, %rax                 # rax = i * n
    
    lea (%rsi, %rax, 8), %r12       # r12 = &A[i*n] (row i of A)
    lea (%rdx, %rax, 8), %r13       # r13 = &B[i*n] (row i of B)
    
    xor %r11, %r11                  # j = 0
    
.loop_j:
    cmp %r11, %rdi
    jge .end_j
    
    # Load elements for this column j
    movsd (%r12, %r11, 8), %xmm4    # A[i][j]
    movsd (%r13, %r11, 8), %xmm5    # B[i][j]
    movsd (%r8, %r11, 8), %xmm6     # x[j]
    
    # Multiply by x[j] and accumulate
    mulsd %xmm6, %xmm4              # xmm4 = A[i][j] * x[j]
    mulsd %xmm6, %xmm5              # xmm5 = B[i][j] * x[j]
    
    addsd %xmm4, %xmm2              # sum_a += A[i][j] * x[j]
    addsd %xmm5, %xmm3              # sum_b += B[i][j] * x[j]
    
    inc %r11
    jmp .loop_j
    
.end_j:
    # Store tmp[i] = sum_a
    movsd %xmm2, (%rcx, %r10, 8)
    
    # Compute y[i] = alpha * sum_a + beta * sum_b
    movsd %xmm2, %xmm4              # xmm4 = sum_a
    mulsd %xmm0, %xmm4              # xmm4 *= alpha
    
    mulsd %xmm1, %xmm3              # xmm3 *= beta
    
    addsd %xmm3, %xmm4              # xmm4 = alpha*sum_a + beta*sum_b
    
    movsd %xmm4, (%r9, %r10, 8)     # y[i] = result
    
    inc %r10
    jmp .loop_i
    
.done:
    pop %r13
    pop %r12
    ret
