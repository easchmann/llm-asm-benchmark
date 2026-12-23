.text
.globl spmv

spmv:
    # Arguments:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8 = val
    # %r9 = x
    # 8(%rsp) = y
    
    movq 8(%rsp), %r10      # %r10 = y pointer
    xorq %r11, %r11         # %r11 = row index
    
.L_row_loop:
    cmpq %rdi, %r11
    jge .L_done
    
    # Get row start index: rax = rowptr[row]
    movq (%rdx, %r11, 8), %rax
    
    # Initialize accumulator for this row
    xorpd %xmm0, %xmm0
    
.L_nnz_loop:
    # Get row end index: rsi = rowptr[row+1]
    movq 8(%rdx, %r11, 8), %rsi
    
    # Check if we've reached the end of this row
    cmpq %rsi, %rax
    jge .L_store_row
    
    # Get column index: rsi = col[ptr]
    movq (%rcx, %rax, 8), %rsi
    
    # Load value: xmm1 = val[ptr]
    movsd (%r8, %rax, 8), %xmm1
    
    # Multiply by x[col[ptr]]: xmm1 *= x[col[ptr]]
    mulsd (%r9, %rsi, 8), %xmm1
    
    # Add to accumulator: xmm0 += xmm1
    addsd %xmm1, %xmm0
    
    # Move to next non-zero
    incq %rax
    jmp .L_nnz_loop
    
.L_store_row:
    # Store the result: y[row] = xmm0
    movsd %xmm0, (%r10, %r11, 8)
    
    # Move to next row
    incq %r11
    jmp .L_row_loop
    
.L_done:
    ret
