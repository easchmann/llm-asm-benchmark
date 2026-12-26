.globl spmv
spmv:
    push r12
    
    # Save rowptr pointer
    mov r12, rdx
    
    # Get y pointer from stack
    # Stack: [r12_saved, ret_addr, y_ptr]
    mov rax, [rsp + 16]
    
    # Initialize row counter
    xor rsi, rsi
    
.Lrow_loop:
    # Check if we've processed all rows
    cmp rsi, rdi
    jge .Ldone
    
    # Load row boundaries
    mov r10, [r12 + rsi*8]      # row_start = rowptr[rsi]
    mov r11, [r12 + rsi*8 + 8]  # row_end = rowptr[rsi+1]
    
    # Initialize accumulator for y[rsi]
    pxor xmm0, xmm0
    
    # Check if row is empty
    cmp r10, r11
    jge .Lstore_result
    
.Lnnz_loop:
    # Check if we've processed all non-zeros in this row
    cmp r10, r11
    jge .Lstore_result
    
    # Load column index: col_idx = col[r10]
    mov rdx, [rcx + r10*8]
    
    # Load matrix value: val_elem = val[r10]
    movsd xmm1, [r8 + r10*8]
    
    # Load vector element: x_elem = x[col_idx]
    movsd xmm2, [r9 + rdx*8]
    
    # Accumulate: sum += val_elem * x_elem
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    # Move to next non-zero in row
    inc r10
    jmp .Lnnz_loop
    
.Lstore_result:
    # Store result: y[rsi] = sum
    movsd [rax + rsi*8], xmm0
    
    # Move to next row
    inc rsi
    jmp .Lrow_loop
    
.Ldone:
    pop r12
    ret
