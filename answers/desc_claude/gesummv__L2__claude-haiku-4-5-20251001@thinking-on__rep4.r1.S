.globl gesummv
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (double *)
    # rdx = B (double *)
    # rcx = tmp (double *)
    # r8 = x (double *)
    # r9 = y (double *)
    
    # Step 1: Compute tmp = A * x
    xorq %r10, %r10          # r10 = i (row index)
    
.loop_rows_A:
    cmpq %rdi, %r10
    jge .done_tmp
    
    xorpd %xmm2, %xmm2     # accumulator = 0.0
    xorq %r11, %r11          # r11 = j (column index)
    
.loop_cols_A:
    cmpq %rdi, %r11
    jge .store_tmp
    
    # Calculate linear index: i*n + j
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # Load A[i][j] and x[j]
    movsd (%rsi, %rax, 8), %xmm3
    movsd (%r8, %r11, 8), %xmm4
    
    # Accumulate: sum += A[i][j] * x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r11
    jmp .loop_cols_A
    
.store_tmp:
    movsd %xmm2, (%rcx, %r10, 8)
    incq %r10
    jmp .loop_rows_A
    
.done_tmp:
    # Step 2: Compute y = alpha * tmp + beta * B * x
    xorq %r10, %r10          # r10 = i (row index)
    
.loop_rows_y:
    cmpq %rdi, %r10
    jge .done
    
    xorpd %xmm2, %xmm2     # accumulator for B*x = 0.0
    xorq %r11, %r11          # r11 = j (column index)
    
.loop_cols_B:
    cmpq %rdi, %r11
    jge .compute_y
    
    # Calculate linear index: i*n + j
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    
    # Load B[i][j] and x[j]
    movsd (%rdx, %rax, 8), %xmm3
    movsd (%r8, %r11, 8), %xmm4
    
    # Accumulate: sum += B[i][j] * x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r11
    jmp .loop_cols_B
    
.compute_y:
    # Load tmp[i]
    movsd (%rcx, %r10, 8), %xmm3
    
    # Compute alpha * tmp[i]
    mulsd %xmm0, %xmm3
    
    # Compute beta * B*x[i]
    mulsd %xmm1, %xmm2
    
    # y[i] = alpha * tmp[i] + beta * B*x[i]
    addsd %xmm2, %xmm3
    
    movsd %xmm3, (%r9, %r10, 8)
    
    incq %r10
    jmp .loop_rows_y
    
.done:
    ret
