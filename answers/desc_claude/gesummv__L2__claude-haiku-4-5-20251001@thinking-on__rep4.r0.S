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
    xor r10, r10          # r10 = i (row index)
    
.loop_rows_A:
    cmp r10, rdi
    jge .done_tmp
    
    xorpd xmm2, xmm2     # accumulator = 0.0
    xor r11, r11          # r11 = j (column index)
    
.loop_cols_A:
    cmp r11, rdi
    jge .store_tmp
    
    # Calculate linear index: i*n + j
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load A[i][j] and x[j]
    movsd xmm3, [rsi + rax*8]
    movsd xmm4, [r8 + r11*8]
    
    # Accumulate: sum += A[i][j] * x[j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r11
    jmp .loop_cols_A
    
.store_tmp:
    movsd [rcx + r10*8], xmm2
    inc r10
    jmp .loop_rows_A
    
.done_tmp:
    # Step 2: Compute y = alpha * tmp + beta * B * x
    xor r10, r10          # r10 = i (row index)
    
.loop_rows_y:
    cmp r10, rdi
    jge .done
    
    xorpd xmm2, xmm2     # accumulator for B*x = 0.0
    xor r11, r11          # r11 = j (column index)
    
.loop_cols_B:
    cmp r11, rdi
    jge .compute_y
    
    # Calculate linear index: i*n + j
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load B[i][j] and x[j]
    movsd xmm3, [rdx + rax*8]
    movsd xmm4, [r8 + r11*8]
    
    # Accumulate: sum += B[i][j] * x[j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r11
    jmp .loop_cols_B
    
.compute_y:
    # Load tmp[i]
    movsd xmm3, [rcx + r10*8]
    
    # Compute alpha * tmp[i]
    mulsd xmm3, xmm0
    
    # Compute beta * B*x[i]
    mulsd xmm2, xmm1
    
    # y[i] = alpha * tmp[i] + beta * B*x[i]
    addsd xmm3, xmm2
    
    movsd [r9 + r10*8], xmm3
    
    inc r10
    jmp .loop_rows_y
    
.done:
    ret
