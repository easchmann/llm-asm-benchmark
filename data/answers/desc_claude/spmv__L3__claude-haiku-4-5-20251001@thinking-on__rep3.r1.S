.globl spmv
spmv:
    pushq %r12
    
    # Arguments:
    # rdi = nrows
    # rsi = ncols (unused in this algorithm)
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+16] = y (after pushing r12)
    
    # Check if nrows <= 0
    testq %rdi, %rdi
    jz .return
    
    # r10 = y pointer
    movq 16(%rsp), %r10
    
    # r11 = current row index
    xorq %r11, %r11
    
.row_loop:
    cmpq %rdi, %r11
    jge .return
    
    # Load row start and end indices from rowptr
    movq (%rdx, %r11, 8), %rax       # rax = rowptr[row]
    movq 8(%rdx, %r11, 8), %r12      # r12 = rowptr[row+1]
    
    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0
    
    # Check if row is empty
    cmpq %r12, %rax
    jge .store_result
    
.nonzero_loop:
    cmpq %r12, %rax
    jge .store_result
    
    # Load column index
    movq (%rcx, %rax, 8), %rsi
    
    # Load matrix value and vector element, multiply and accumulate
    movsd (%r8, %rax, 8), %xmm1      # xmm1 = val[j]
    mulsd (%r9, %rsi, 8), %xmm1      # xmm1 *= x[col[j]]
    addsd %xmm1, %xmm0               # sum += product
    
    incq %rax
    jmp .nonzero_loop
    
.store_result:
    # Store result in y[row]
    movsd %xmm0, (%r10, %r11, 8)
    
    # Move to next row
    incq %r11
    jmp .row_loop
    
.return:
    popq %r12
    ret
