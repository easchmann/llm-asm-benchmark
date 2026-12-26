.text
.globl trmv

trmv:
    # Arguments:
    # rdi = n
    # rsi = L (lower triangular matrix, row-major)
    # rdx = x (input vector)
    # rcx = y (output vector)
    
    xor r8, r8              # i = 0
    
.loop_rows:
    cmp r8, rdi             # if i >= n, done
    jge .exit
    
    # Compute row offset i*n
    mov r9, r8
    imul r9, rdi            # r9 = i*n
    
    # Initialize accumulator to 0
    xorpd xmm0, xmm0
    
    # Loop through columns j = 0 to i (lower triangle)
    xor r10, r10            # j = 0
    
.loop_cols:
    cmp r10, r8             # if j > i, done with this row
    jg .store_y
    
    # Compute linear index: i*n + j
    lea r11, [r9 + r10]
    
    # Load L[i*n + j] and x[j]
    movsd xmm1, [rsi + r11*8]
    movsd xmm2, [rdx + r10*8]
    
    # Accumulate: y_acc += L[i*n + j] * x[j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r10
    jmp .loop_cols
    
.store_y:
    # Store y[i] = accumulated value
    movsd [rcx + r8*8], xmm0
    
    inc r8
    jmp .loop_rows
    
.exit:
    ret
