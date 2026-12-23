.globl spmv
spmv:
    push r12
    
    # Arguments:
    # rdi = nrows
    # rsi = ncols (unused in this algorithm)
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+16] = y (after pushing r12)
    
    # Check if nrows <= 0
    test rdi, rdi
    jz .return
    
    # r10 = y pointer
    mov r10, [rsp+16]
    
    # r11 = current row index
    xor r11, r11
    
.row_loop:
    cmp r11, rdi
    jge .return
    
    # Load row start and end indices from rowptr
    mov rax, [rdx + r11*8]       # rax = rowptr[row]
    mov r12, [rdx + r11*8 + 8]   # r12 = rowptr[row+1]
    
    # Initialize sum to 0.0
    xorpd xmm0, xmm0
    
    # Check if row is empty
    cmp rax, r12
    jge .store_result
    
    # rax = current index in col/val arrays
    
.nonzero_loop:
    cmp rax, r12
    jge .store_result
    
    # Load column index
    mov rsi, [rcx + rax*8]
    
    # Load matrix value and vector element, multiply and accumulate
    movsd xmm1, [r8 + rax*8]      # xmm1 = val[j]
    mulsd xmm1, [r9 + rsi*8]      # xmm1 *= x[col[j]]
    addsd xmm0, xmm1              # sum += product
    
    inc rax
    jmp .nonzero_loop
    
.store_result:
    # Store result in y[row]
    movsd [r10 + r11*8], xmm0
    
    # Move to next row
    inc r11
    jmp .row_loop
    
.return:
    pop r12
    ret
