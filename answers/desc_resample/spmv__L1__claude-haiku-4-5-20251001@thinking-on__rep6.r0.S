.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V x86-64 calling convention):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr (pointer to long array)
    # rcx = col (pointer to long array)
    # r8 = val (pointer to double array)
    # r9 = x (pointer to double array)
    # [rsp+8] = y (pointer to double array)
    
    movq 8(%rsp), %r10              # r10 = y pointer
    xorq %rax, %rax                 # rax = i = 0 (row counter)
    
.row_loop:
    # Load rowptr[i] and rowptr[i+1] to get the range of nonzeros in row i
    movq (%rdx,%rax,8), %r11        # r11 = rowptr[i] (start index)
    movq 8(%rdx,%rax,8), %r12       # r12 = rowptr[i+1] (end index)
    
    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0              # xmm0 = 0.0 (double)
    
    # Check if row is empty
    cmpq %r12, %r11
    jge .store_sum                  # if rowptr[i] >= rowptr[i+1], skip to store
    
.nnz_loop:
    # Load col[k] (column index)
    movq (%rcx,%r11,8), %r13        # r13 = col[k]
    
    # Load val[k]
    movsd (%r8,%r11,8), %xmm1       # xmm1 = val[k]
    
    # Load x[col[k]]
    movsd (%r9,%r13,8), %xmm2       # xmm2 = x[col[k]]
    
    # Multiply val[k] * x[col[k]]
    mulsd %xmm2, %xmm1              # xmm1 = xmm1 * xmm2
    
    # Accumulate: y[i] += val[k] * x[col[k]]
    addsd %xmm1, %xmm0              # xmm0 = xmm0 + xmm1
    
    # Next nonzero in this row
    incq %r11
    cmpq %r12, %r11                 # while k < rowptr[i+1]
    jl .nnz_loop
    
.store_sum:
    # Store y[i] = sum
    movsd %xmm0, (%r10,%rax,8)      # y[i] = xmm0
    
    # Next row
    incq %rax                       # i++
    cmpq %rdi, %rax                 # while i < nrows
    jl .row_loop
    
    ret
