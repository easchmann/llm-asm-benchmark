.globl trmv

trmv:
    # Arguments:
    # rdi = n
    # rsi = L (pointer to matrix)
    # rdx = x (pointer to vector)
    # rcx = y (pointer to output vector)
    
    # We need to compute y[i] = sum(L[i][j] * x[j]) for j from 0 to i
    # L is stored row-major, so L[i][j] is at address L + (i*n + j)*8
    
    cmpq $0, %rdi         # Check if n <= 0
    jle .done
    
    xorq %r8, %r8         # r8 = i (loop counter for rows)
    
.row_loop:
    cmpq %rdi, %r8        # Check if i >= n
    jge .done
    
    # Compute y[i]
    xorpd %xmm0, %xmm0    # xmm0 = 0.0 (accumulator)
    xorq %r9, %r9         # r9 = j (loop counter for columns)
    
.col_loop:
    cmpq %r8, %r9         # Check if j > i
    jg .col_done
    
    # Load L[i][j]
    # Address: L + (i*n + j)*8
    movq %r8, %r10
    imulq %rdi, %r10      # r10 = i * n
    addq %r9, %r10        # r10 = i*n + j
    shlq $3, %r10         # r10 = (i*n + j) * 8
    movsd (%rsi, %r10), %xmm1  # xmm1 = L[i][j]
    
    # Load x[j]
    movq %r9, %r10
    shlq $3, %r10         # r10 = j * 8
    movsd (%rdx, %r10), %xmm2  # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1    # xmm1 = L[i][j] * x[j]
    addsd %xmm1, %xmm0    # xmm0 += xmm1
    
    incq %r9              # j++
    jmp .col_loop
    
.col_done:
    # Store y[i]
    movq %r8, %r10
    shlq $3, %r10         # r10 = i * 8
    movsd %xmm0, (%rcx, %r10)  # y[i] = xmm0
    
    incq %r8              # i++
    jmp .row_loop
    
.done:
    ret
