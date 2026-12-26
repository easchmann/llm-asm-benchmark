.globl trmv
trmv:
    # rdi = n
    # rsi = L (pointer to matrix, row-major)
    # rdx = x (pointer to vector)
    # rcx = y (pointer to output vector)
    
    xorq %rax, %rax           # i = 0
    
.row_loop:
    cmpq %rdi, %rax           # if i >= n, done
    jge .done
    
    # Calculate address of L[i][0]: L + i*n*8
    movq %rax, %r9            # r9 = i
    imulq %rdi, %r9           # r9 = i*n
    leaq (%rsi, %r9, 8), %r9  # r9 = L + (i*n)*8
    
    xorpd %xmm0, %xmm0        # sum = 0.0 (double precision)
    xorq %r8, %r8             # j = 0
    
.col_loop:
    cmpq %rax, %r8            # if j > i, done with this row
    jg .next_row
    
    # Load L[i][j] and x[j]
    movsd (%r9, %r8, 8), %xmm1    # xmm1 = L[i][j]
    movsd (%rdx, %r8, 8), %xmm2   # xmm2 = x[j]
    
    # Multiply and accumulate: sum += L[i][j] * x[j]
    mulsd %xmm2, %xmm1        # xmm1 = L[i][j] * x[j]
    addsd %xmm1, %xmm0        # xmm0 = xmm0 + xmm1
    
    incq %r8                   # j++
    jmp .col_loop
    
.next_row:
    # Store y[i] = sum
    movsd %xmm0, (%rcx, %rax, 8)
    
    incq %rax                  # i++
    jmp .row_loop
    
.done:
    ret
