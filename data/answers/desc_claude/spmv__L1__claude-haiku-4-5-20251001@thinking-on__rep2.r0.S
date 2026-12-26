.globl spmv
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi: nrows
    # rsi: ncols (unused)
    # rdx: rowptr
    # rcx: col
    # r8: val
    # r9: x
    # [rsp+8]: y (first stack argument)
    
    push r12
    push r13
    
    # Load y pointer from stack (7th parameter)
    mov rax, [rsp + 24]
    
    # Early exit if nrows <= 0
    test rdi, rdi
    jz .done
    
    # Initialize row counter
    xor r10, r10
    
.row_loop:
    # Check if we've processed all rows
    cmp r10, rdi
    jge .done
    
    # Load row start and end indices from rowptr
    mov r11, [rdx + r10*8]        # rowptr[i]
    mov r12, [rdx + r10*8 + 8]    # rowptr[i+1]
    
    # Initialize accumulator for this row
    xorpd xmm0, xmm0
    
    # Skip inner loop if row is empty
    cmp r11, r12
    jge .store_result
    
.element_loop:
    # Check if we've processed all elements in this row
    cmp r11, r12
    jge .store_result
    
    # Load column index
    mov r13, [rcx + r11*8]
    
    # Load val[k] and x[col[k]]
    movsd xmm1, [r8 + r11*8]
    movsd xmm2, [r9 + r13*8]
    
    # Accumulate: xmm0 += val[k] * x[col[k]]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    # Move to next element in row
    inc r11
    jmp .element_loop
    
.store_result:
    # Store y[i]
    movsd [rax + r10*8], xmm0
    
    # Move to next row
    inc r10
    jmp .row_loop
    
.done:
    pop r13
    pop r12
    ret
