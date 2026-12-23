.globl spmv

spmv:
    # Arguments (System V AMD64 ABI):
    # %rdi: nrows
    # %rsi: ncols
    # %rdx: rowptr
    # %rcx: col
    # %r8: val
    # %r9: x
    # 8(%rsp): y
    
    movq 8(%rsp), %rax  # %rax = y
    
    xorq %r10, %r10      # %r10 = i (row counter)
    
.row_loop:
    cmpq %r10, %rdi
    jge .done
    
    # Initialize y[i] = 0.0
    xorpd %xmm0, %xmm0  # %xmm0 = accumulator for row i
    
    # Get rowptr[i] and rowptr[i+1]
    movq (%rdx,%r10,8), %r11        # %r11 = rowptr[i]
    movq 8(%rdx,%r10,8), %r12       # %r12 = rowptr[i+1]
    
.nnz_loop:
    cmpq %r12, %r11
    jge .store_result
    
    # Get column index: col[r11]
    movq (%rcx,%r11,8), %r13        # %r13 = col[r11]
    
    # Get value: val[r11]
    movsd (%r8,%r11,8), %xmm1       # %xmm1 = val[r11]
    
    # Get vector element: x[col[r11]]
    movsd (%r9,%r13,8), %xmm2       # %xmm2 = x[r13]
    
    # Multiply and accumulate: y[i] += val[r11] * x[r13]
    mulsd %xmm2, %xmm1              # %xmm1 = val[r11] * x[r13]
    addsd %xmm1, %xmm0              # %xmm0 += product
    
    # Next nonzero in row
    incq %r11
    jmp .nnz_loop
    
.store_result:
    # Store y[i] = xmm0
    movsd %xmm0, (%rax,%r10,8)
    
    # Next row
    incq %r10
    jmp .row_loop
    
.done:
    ret
