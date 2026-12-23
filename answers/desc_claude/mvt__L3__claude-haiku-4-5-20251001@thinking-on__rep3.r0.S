.globl mvt
mvt:
    # Arguments (System V AMD64 ABI):
    # rdi: n
    # rsi: x1 (double *)
    # rdx: x2 (double *)
    # rcx: y_1 (const double *)
    # r8:  y_2 (const double *)
    # r9:  A (const double *)
    
    # First operation: x1 += A @ y_1
    # For each row i, compute dot product with y_1 and add to x1[i]
    
    xor rax, rax                # i = 0
    
.L_op1_row:
    cmp rax, rdi                # if i >= n, done
    jge .L_op1_done
    
    # Load x1[i]
    movsd xmm0, [rsi + rax*8]
    
    # Compute offset to start of row i: i*n
    mov r10, rax
    imul r10, rdi               # r10 = i*n
    
    # Initialize accumulator for dot product
    xorpd xmm1, xmm1
    
    xor r11, r11                # j = 0
    
.L_op1_col:
    cmp r11, rdi                # if j >= n, done with this row
    jge .L_op1_col_done
    
    # Compute linear index: i*n + j
    mov r12, r10
    add r12, r11
    
    # Load A[i*n + j] and y_1[j]
    movsd xmm2, [r9 + r12*8]
    movsd xmm3, [rcx + r11*8]
    
    # Multiply and accumulate
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r11
    jmp .L_op1_col
    
.L_op1_col_done:
    # Store x1[i] = old_x1[i] + dot_product
    addsd xmm0, xmm1
    movsd [rsi + rax*8], xmm0
    
    inc rax
    jmp .L_op1_row
    
.L_op1_done:
    
    # Second operation: x2 += A^T @ y_2
    # For each column j, compute dot product with y_2 and add to x2[j]
    
    xor rax, rax                # j = 0
    
.L_op2_col:
    cmp rax, rdi                # if j >= n, done
    jge .L_op2_done
    
    # Load x2[j]
    movsd xmm0, [rdx + rax*8]
    
    # Initialize accumulator for dot product
    xorpd xmm1, xmm1
    
    xor r10, r10                # i = 0
    
.L_op2_row:
    cmp r10, rdi                # if i >= n, done with this column
    jge .L_op2_row_done
    
    # Compute linear index: i*n + j
    mov r11, r10
    imul r11, rdi               # r11 = i*n
    add r11, rax                # r11 = i*n + j
    
    # Load A[i*n + j] and y_2[i]
    movsd xmm2, [r9 + r11*8]
    movsd xmm3, [r8 + r10*8]
    
    # Multiply and accumulate
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r10
    jmp .L_op2_row
    
.L_op2_row_done:
    # Store x2[j] = old_x2[j] + dot_product
    addsd xmm0, xmm1
    movsd [rdx + rax*8], xmm0
    
    inc rax
    jmp .L_op2_col
    
.L_op2_done:
    ret
