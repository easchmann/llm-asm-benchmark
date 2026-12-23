.globl mvt
mvt:
    pushq %r12                     # Save r12 (callee-saved register)
    
    # Arguments (System V AMD64 ABI):
    # rdi: n
    # rsi: x1 (double *)
    # rdx: x2 (double *)
    # rcx: y_1 (const double *)
    # r8:  y_2 (const double *)
    # r9:  A (const double *)
    
    # First operation: x1 += A @ y_1
    # For each row i, compute dot product with y_1 and add to x1[i]
    
    xorq %rax, %rax                # i = 0
    
.L_op1_row:
    cmpq %rdi, %rax                # if i >= n, done
    jge .L_op1_done
    
    # Load x1[i]
    movsd (%rsi,%rax,8), %xmm0
    
    # Compute offset to start of row i: i*n
    movq %rax, %r10
    imulq %rdi, %r10               # r10 = i*n
    
    # Initialize accumulator for dot product
    xorpd %xmm1, %xmm1
    
    xorq %r11, %r11                # j = 0
    
.L_op1_col:
    cmpq %rdi, %r11                # if j >= n, done with this row
    jge .L_op1_col_done
    
    # Compute linear index: i*n + j
    movq %r10, %r12
    addq %r11, %r12
    
    # Load A[i*n + j] and y_1[j]
    movsd (%r9,%r12,8), %xmm2
    movsd (%rcx,%r11,8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r11
    jmp .L_op1_col
    
.L_op1_col_done:
    # Store x1[i] = old_x1[i] + dot_product
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    
    incq %rax
    jmp .L_op1_row
    
.L_op1_done:
    
    # Second operation: x2 += A^T @ y_2
    # For each column j, compute dot product with y_2 and add to x2[j]
    
    xorq %rax, %rax                # j = 0
    
.L_op2_col:
    cmpq %rdi, %rax                # if j >= n, done
    jge .L_op2_done
    
    # Load x2[j]
    movsd (%rdx,%rax,8), %xmm0
    
    # Initialize accumulator for dot product
    xorpd %xmm1, %xmm1
    
    xorq %r10, %r10                # i = 0
    
.L_op2_row:
    cmpq %rdi, %r10                # if i >= n, done with this column
    jge .L_op2_row_done
    
    # Compute linear index: i*n + j
    movq %r10, %r11
    imulq %rdi, %r11               # r11 = i*n
    addq %rax, %r11                # r11 = i*n + j
    
    # Load A[i*n + j] and y_2[i]
    movsd (%r9,%r11,8), %xmm2
    movsd (%r8,%r10,8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r10
    jmp .L_op2_row
    
.L_op2_row_done:
    # Store x2[j] = old_x2[j] + dot_product
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    
    incq %rax
    jmp .L_op2_col
    
.L_op2_done:
    popq %r12                      # Restore r12
    ret
