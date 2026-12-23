.globl spmv
spmv:
    # Arguments (System V x86-64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp + 8] = y (7th argument on stack)
    
    mov rax, [rsp + 8]    # rax = y
    xor r10, r10          # r10 = row index
    
.row_loop:
    cmp r10, rdi
    jge .done
    
    # Load rowptr[r10] and rowptr[r10+1]
    mov r11, [rdx + r10*8]        # r11 = rowptr[r10] (start index)
    mov r12, [rdx + r10*8 + 8]    # r12 = rowptr[r10+1] (end index)
    
    # Initialize accumulator for y[r10]
    xorpd xmm0, xmm0              # xmm0 = 0.0
    
.element_loop:
    cmp r11, r12
    jge .store_result
    
    # Get column index for this nonzero
    mov r13, [rcx + r11*8]        # r13 = col[r11]
    
    # Compute val[r11] * x[col[r11]] and accumulate
    movsd xmm1, [r8 + r11*8]      # xmm1 = val[r11]
    mulsd xmm1, [r9 + r13*8]      # xmm1 *= x[col[r11]]
    addsd xmm0, xmm1              # xmm0 += val[r11] * x[col[r11]]
    
    # Move to next nonzero in row
    inc r11
    jmp .element_loop
    
.store_result:
    # Store accumulated result in y[r10]
    movsd [rax + r10*8], xmm0     # y[r10] = xmm0
    
    # Move to next row
    inc r10
    jmp .row_loop
    
.done:
    ret
