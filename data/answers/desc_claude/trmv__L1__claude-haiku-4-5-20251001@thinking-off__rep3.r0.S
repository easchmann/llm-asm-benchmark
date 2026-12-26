.globl trmv

trmv:
    # Arguments:
    # rdi = n
    # rsi = L (pointer to matrix)
    # rdx = x (pointer to vector)
    # rcx = y (pointer to output vector)
    
    # We need to compute y[i] = sum(L[i][j] * x[j]) for j from 0 to i
    # L is stored row-major, so L[i][j] is at address L + (i*n + j)*8
    
    cmp $0, rdi          # Check if n <= 0
    jle .done
    
    xor r8, r8           # r8 = i (loop counter for rows)
    
.row_loop:
    cmp r8, rdi          # Check if i >= n
    jge .done
    
    # Compute y[i]
    xorpd %xmm0, %xmm0   # xmm0 = 0.0 (accumulator)
    xor r9, r9           # r9 = j (loop counter for columns)
    
.col_loop:
    cmp r9, r8           # Check if j > i
    jg .col_done
    
    # Load L[i][j]
    # Address: L + (i*n + j)*8
    mov r8, r10
    imul rdi, r10        # r10 = i * n
    add r9, r10          # r10 = i*n + j
    shl r10, 3           # r10 = (i*n + j) * 8
    movsd (rsi, r10), %xmm1  # xmm1 = L[i][j]
    
    # Load x[j]
    mov r9, r10
    shl r10, 3           # r10 = j * 8
    movsd (rdx, r10), %xmm2  # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1   # xmm1 = L[i][j] * x[j]
    addsd %xmm1, %xmm0   # xmm0 += xmm1
    
    inc r9               # j++
    jmp .col_loop
    
.col_done:
    # Store y[i]
    mov r8, r10
    shl r10, 3           # r10 = i * 8
    movsd %xmm0, (rcx, r10)  # y[i] = xmm0
    
    inc r8               # i++
    jmp .row_loop
    
.done:
    ret
