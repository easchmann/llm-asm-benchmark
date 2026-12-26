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
    pxor %xmm0, %xmm0        # xmm0 = 0.0
    xorq %r10, %r10          # r10 = counter for y
    
.init_y_loop:
    cmpq %rsi, %r10          # r10 < n?
    jge .init_y_done
    movsd %xmm0, (%r8,%r10,8) # y[r10] = 0.0
    incq %r10
    jmp .init_y_loop
    
.init_y_done:
    # For each row i of A (from 0 to m-1)
    xorq %r10, %r10          # r10 = i (row counter)
    
.row_loop:
    cmpq %rdi, %r10          # i < m?
    jge .done
    
    # Compute tmp[i] = sum of A[i][j] * x[j] for j from 0 to n-1
    pxor %xmm0, %xmm0        # xmm0 = accumulator (0.0)
    xorq %r11, %r11          # r11 = j (column counter)
    
.dot_product_loop:
    cmpq %rsi, %r11          # j < n?
    jge .dot_product_done
    
    # Calculate A[i*n + j]
    movq %r10, %rax
    imulq %rsi, %rax         # rax = i * n
    addq %r11, %rax          # rax = i * n + j
    
    # Load A[i*n + j] and x[j], multiply and accumulate
    movsd (%rdx,%rax,8), %xmm1 # xmm1 = A[i*n + j]
    movsd (%rcx,%r11,8), %xmm2 # xmm2 = x[j]
    mulsd %xmm2, %xmm1        # xmm1 = A[i*n + j] * x[j]
    addsd %xmm1, %xmm0        # xmm0 += A[i*n + j] * x[j]
    
    incq %r11
    jmp .dot_product_loop
    
.dot_product_done:
    # Store tmp[i]
    movsd %xmm0, (%r9,%r10,8)
    
    # For each column j of A, update y[j] += A[i][j] * tmp[i]
    xorq %r11, %r11          # r11 = j (column counter)
    
.update_y_loop:
    cmpq %rsi, %r11          # j < n?
    jge .update_y_done
    
    # Calculate A[i*n + j]
    movq %r10, %rax
    imulq %rsi, %rax         # rax = i * n
    addq %r11, %rax          # rax = i * n + j
    
    # Load A[i*n + j] and tmp[i], multiply
    movsd (%rdx,%rax,8), %xmm1 # xmm1 = A[i*n + j]
    movsd (%r9,%r10,8), %xmm2  # xmm2 = tmp[i]
    mulsd %xmm2, %xmm1        # xmm1 = A[i*n + j] * tmp[i]
    
    # Load y[j], add the product, and store back
    movsd (%r8,%r11,8), %xmm3  # xmm3 = y[j]
    addsd %xmm1, %xmm3         # xmm3 = y[j] + A[i][j] * tmp[i]
    movsd %xmm3, (%r8,%r11,8)  # y[j] = xmm3
    
    incq %r11
    jmp .update_y_loop
    
.update_y_done:
    # Move to next row
    incq %r10
    jmp .row_loop
    
.done:
    ret
