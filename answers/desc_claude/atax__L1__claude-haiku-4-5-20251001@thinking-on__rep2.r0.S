.globl atax
.type atax, @function
atax:
    # Arguments (System V AMD64 ABI):
    # rdi = m (long) - number of rows
    # rsi = n (long) - number of columns
    # rdx = A (const double *) - m x n matrix in row-major order
    # rcx = x (const double *) - n-element vector
    # r8 = y (double *) - n-element output vector
    # r9 = tmp (double *) - m-element scratch vector
    
    # Initialize y to all zeros
    pxor xmm0, xmm0          # xmm0 = 0.0
    xor r10, r10             # r10 = counter for y
    
.init_y_loop:
    cmp r10, rsi             # r10 < n?
    jge .init_y_done
    movsd [r8 + r10*8], xmm0 # y[r10] = 0.0
    inc r10
    jmp .init_y_loop
    
.init_y_done:
    # For each row i of A (from 0 to m-1)
    xor r11, r11             # r11 = i (row counter)
    
.row_loop:
    cmp r11, rdi             # i < m?
    jge .done
    
    # Compute tmp[i] = sum of A[i][j] * x[j] for j from 0 to n-1
    pxor xmm0, xmm0          # xmm0 = accumulator (0.0)
    xor r12, r12             # r12 = j (column counter)
    
.dot_product_loop:
    cmp r12, rsi             # j < n?
    jge .dot_product_done
    
    # Calculate A[i*n + j]
    mov rax, r11
    imul rax, rsi            # rax = i * n
    add rax, r12             # rax = i * n + j
    
    # Load A[i*n + j] and x[j], multiply and accumulate
    movsd xmm1, [rdx + rax*8] # xmm1 = A[i*n + j]
    movsd xmm2, [rcx + r12*8] # xmm2 = x[j]
    mulsd xmm1, xmm2          # xmm1 = A[i*n + j] * x[j]
    addsd xmm0, xmm1          # xmm0 += A[i*n + j] * x[j]
    
    inc r12
    jmp .dot_product_loop
    
.dot_product_done:
    # Store tmp[i]
    movsd [r9 + r11*8], xmm0
    
    # For each column j of A, update y[j] += A[i][j] * tmp[i]
    xor r12, r12             # r12 = j (column counter)
    
.update_y_loop:
    cmp r12, rsi             # j < n?
    jge .update_y_done
    
    # Calculate A[i*n + j]
    mov rax, r11
    imul rax, rsi            # rax = i * n
    add rax, r12             # rax = i * n + j
    
    # Load A[i*n + j] and tmp[i], multiply
    movsd xmm1, [rdx + rax*8] # xmm1 = A[i*n + j]
    movsd xmm2, [r9 + r11*8]  # xmm2 = tmp[i]
    mulsd xmm1, xmm2          # xmm1 = A[i*n + j] * tmp[i]
    
    # Load y[j], add the product, and store back
    movsd xmm3, [r8 + r12*8]   # xmm3 = y[j]
    addsd xmm3, xmm1           # xmm3 = y[j] + A[i*n + j] * tmp[i]
    movsd [r8 + r12*8], xmm3   # y[j] = xmm3
    
    inc r12
    jmp .update_y_loop
    
.update_y_done:
    # Move to next row
    inc r11
    jmp .row_loop
    
.done:
    ret
