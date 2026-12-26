.globl spmv
spmv:
    # Arguments (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols (unused)
    # %rdx = rowptr
    # %rcx = col
    # %r8 = val
    # %r9 = x
    # 8(%rsp) = y (7th argument on stack)
    
    # Save callee-saved register r12
    pushq %r12
    
    # Load y pointer from stack (now at 16(%rsp) after push)
    movq 16(%rsp), %r10
    
    # Early exit if nrows <= 0
    testq %rdi, %rdi
    jle .L_done
    
    # Initialize row counter
    xorq %r11, %r11
    
.L_row_loop:
    # Get the range of nonzeros for current row
    # rax = rowptr[row]
    movq (%rdx,%r11,8), %rax
    
    # rsi = rowptr[row+1]
    movq 8(%rdx,%r11,8), %rsi
    
    # Initialize accumulator for y[row] = 0.0
    xorpd %xmm0, %xmm0
    
    # Skip if row is empty (rowptr[row] == rowptr[row+1])
    cmpq %rsi, %rax
    jge .L_row_done
    
.L_nnz_loop:
    # Exit inner loop if we've processed all nonzeros in this row
    cmpq %rsi, %rax
    jge .L_row_done
    
    # Load col[idx] into r12
    movq (%rcx,%rax,8), %r12
    
    # Load val[idx] into xmm1
    movsd (%r8,%rax,8), %xmm1
    
    # Load x[col[idx]] into xmm2
    movsd (%r9,%r12,8), %xmm2
    
    # Multiply val[idx] * x[col[idx]]
    mulsd %xmm2, %xmm1
    
    # Accumulate: y[row] += val[idx] * x[col[idx]]
    addsd %xmm1, %xmm0
    
    # Move to next nonzero
    incq %rax
    jmp .L_nnz_loop
    
.L_row_done:
    # Store result: y[row] = xmm0
    movsd %xmm0, (%r10,%r11,8)
    
    # Move to next row
    incq %r11
    cmpq %rdi, %r11
    jl .L_row_loop
    
.L_done:
    # Restore callee-saved register
    popq %r12
    ret
