.globl gesummv
.type gesummv, @function
gesummv:
    # Parameters (System V AMD64 ABI):
    # rdi: n (long)
    # xmm0: alpha (double)
    # xmm1: beta (double)
    # rsi: A (const double *)
    # rdx: B (const double *)
    # rcx: tmp (double *)
    # r8: x (const double *)
    # r9: y (double *)
    
    push %rbp
    mov %rsp, %rbp
    
    # Check if n <= 0 (n should be >= 1, but be safe)
    test %rdi, %rdi
    jle .done
    
    # Save alpha and beta in red zone for later use
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    
    # Initialize row index i = 0
    xor %r10, %r10
    
.loop_i:
    # Exit if i >= n
    cmp %r10, %rdi
    jle .done
    
    # Initialize accumulators for tmp[i] and y[i]
    xorpd %xmm2, %xmm2       # xmm2 = sum of A[i][j] * x[j]
    xorpd %xmm3, %xmm3       # xmm3 = sum of B[i][j] * x[j]
    
    # Initialize column index j = 0
    xor %r11, %r11
    
.loop_j:
    # Exit inner loop if j >= n
    cmp %r11, %rdi
    jle .done_j
    
    # Compute row_offset = i * n + j for matrix access
    mov %r10, %rax
    imul %rdi, %rax          # rax = i * n
    add %r11, %rax           # rax = i * n + j
    
    # Load A[i][j], B[i][j], and x[j]
    movsd (%rsi, %rax, 8), %xmm4   # xmm4 = A[i][j]
    movsd (%rdx, %rax, 8), %xmm5   # xmm5 = B[i][j]
    movsd (%r8, %r11, 8), %xmm6    # xmm6 = x[j]
    
    # Accumulate: tmp[i] += A[i][j] * x[j]
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm2
    
    # Accumulate: y[i] += B[i][j] * x[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    
    # Increment j and continue inner loop
    inc %r11
    jmp .loop_j
    
.done_j:
    # Store tmp[i]
    movsd %xmm2, (%rcx, %r10, 8)
    
    # Load alpha and beta
    movsd -8(%rbp), %xmm4
    movsd -16(%rbp), %xmm5
    
    # Compute y[i] = alpha * tmp[i] + beta * (sum of B[i][j] * x[j])
    mulsd %xmm2, %xmm4       # xmm4 = alpha * tmp[i]
    mulsd %xmm3, %xmm5       # xmm5 = beta * y_temp
    addsd %xmm5, %xmm4       # xmm4 = alpha * tmp[i] + beta * y_temp
    
    # Store y[i]
    movsd %xmm4, (%r9, %r10, 8)
    
    # Increment i and continue outer loop
    inc %r10
    jmp .loop_i
    
.done:
    pop %rbp
    ret
