.text
.globl trmv

trmv:
    # Arguments:
    # rdi = n
    # rsi = L (lower triangular matrix, row-major)
    # rdx = x (input vector)
    # rcx = y (output vector)
    
    xorq %r8, %r8              # i = 0
    
.loop_rows:
    cmpq %rdi, %r8             # if i >= n, done
    jge .exit
    
    # Compute row offset i*n
    movq %r8, %r9
    imulq %rdi, %r9            # r9 = i*n
    
    # Initialize accumulator to 0
    xorpd %xmm0, %xmm0
    
    # Loop through columns j = 0 to i (lower triangle)
    xorq %r10, %r10            # j = 0
    
.loop_cols:
    cmpq %r8, %r10             # if j > i, done with this row
    jg .store_y
    
    # Compute linear index: i*n + j
    leaq 0(%r9, %r10), %r11
    
    # Load L[i*n + j] and x[j]
    movsd 0(%rsi, %r11, 8), %xmm1
    movsd 0(%rdx, %r10, 8), %xmm2
    
    # Accumulate: y_acc += L[i*n + j] * x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .loop_cols
    
.store_y:
    # Store y[i] = accumulated value
    movsd %xmm0, 0(%rcx, %r8, 8)
    
    incq %r8
    jmp .loop_rows
    
.exit:
    ret
