.globl spmv
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols (unused, can reuse)
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (7th argument on stack)
    
    # Save callee-saved register r12
    push r12
    
    # Load y pointer from stack (now at [rsp+16] after push)
    mov r10, [rsp+16]
    
    # Early exit if nrows <= 0
    test rdi, rdi
    jle .L_done
    
    # Initialize row counter
    xor r11, r11
    
.L_row_loop:
    # Get the range of nonzeros for current row
    # rax = rowptr[row]
    mov rax, [rdx + r11*8]
    
    # rsi = rowptr[row+1]
    mov rsi, [rdx + r11*8 + 8]
    
    # Initialize accumulator for y[row] = 0.0
    xorpd xmm0, xmm0
    
    # Skip if row is empty (rowptr[row] == rowptr[row+1])
    cmp rax, rsi
    jge .L_row_done
    
.L_nnz_loop:
    # Exit inner loop if we've processed all nonzeros in this row
    cmp rax, rsi
    jge .L_row_done
    
    # Load col[idx] into r12
    mov r12, [rcx + rax*8]
    
    # Load val[idx] into xmm1
    movsd xmm1, [r8 + rax*8]
    
    # Load x[col[idx]] into xmm2
    movsd xmm2, [r9 + r12*8]
    
    # Multiply val[idx] * x[col[idx]]
    mulsd xmm1, xmm2
    
    # Accumulate: y[row] += val[idx] * x[col[idx]]
    addsd xmm0, xmm1
    
    # Move to next nonzero
    inc rax
    jmp .L_nnz_loop
    
.L_row_done:
    # Store result: y[row] = xmm0
    movsd [r10 + r11*8], xmm0
    
    # Move to next row
    inc r11
    cmp r11, rdi
    jl .L_row_loop
    
.L_done:
    # Restore callee-saved register
    pop r12
    ret
