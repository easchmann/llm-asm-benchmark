.globl spmv
.type spmv, @function
spmv:
    # Arguments:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8 = val
    # %r9 = x
    # 32(%rsp) = y (after pushing 3 callee-saved registers)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    
    # Get y pointer from stack
    movq 32(%rsp), %rbx
    
    # Initialize row counter to 0
    xorq %r10, %r10
    
.Lrow_loop:
    # Check if i >= nrows
    cmpq %rdi, %r10
    jge .Lexit
    
    # Load row_start = rowptr[i]
    movq (%rdx,%r10,8), %r12
    
    # Load row_end = rowptr[i+1]
    movq 8(%rdx,%r10,8), %r13
    
    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0
    
    # Initialize nnz counter to row_start
    movq %r12, %r11
    
.Lnnz_loop:
    # Check if j >= row_end
    cmpq %r13, %r11
    jge .Lnnz_done
    
    # Load col_idx = col[j]
    movq (%rcx,%r11,8), %rax
    
    # Load val[j]
    movsd (%r8,%r11,8), %xmm1
    
    # Load x[col_idx]
    movsd (%r9,%rax,8), %xmm2
    
    # Compute val[j] * x[col_idx]
    mulsd %xmm2, %xmm1
    
    # Add to accumulator
    addsd %xmm1, %xmm0
    
    # Increment j
    incq %r11
    
    # Continue inner loop
    jmp .Lnnz_loop
    
.Lnnz_done:
    # Store result in y[i]
    movsd %xmm0, (%rbx,%r10,8)
    
    # Increment i
    incq %r10
    
    # Continue outer loop
    jmp .Lrow_loop
    
.Lexit:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    
    ret
