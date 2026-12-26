.globl spmv
spmv:
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments (System V AMD64 ABI):
    # %rdi = nrows (long)
    # %rsi = ncols (long)
    # %rdx = rowptr (const long*)
    # %rcx = col (const long*)
    # %r8 = val (const double*)
    # %r9 = x (const double*)
    # 40(%rsp) = y (double*) [7th argument after 4 pushes of 8 bytes each]
    
    # Load y pointer from stack
    movq 40(%rsp), %r15
    
    # Main loop over rows
    # %r10 = current row index
    xorq %r10, %r10
    
.L_row_loop:
    # Check if we've processed all rows
    cmpq %rdi, %r10
    jge .L_done
    
    # Load row boundaries from rowptr
    movq (%rdx,%r10,8), %r11        # %r11 = rowptr[row]
    movq 8(%rdx,%r10,8), %r12       # %r12 = rowptr[row+1]
    
    # Initialize sum for this row to 0.0
    xorpd %xmm0, %xmm0
    
    # Inner loop over nonzeros in this row
    # %r13 = current index in col/val arrays
    movq %r11, %r13
    
.L_elem_loop:
    # Check if we've processed all nonzeros in this row
    cmpq %r12, %r13
    jge .L_store_result
    
    # Load column index: col[r13]
    movq (%rcx,%r13,8), %r14
    
    # Load value: val[r13]
    movsd (%r8,%r13,8), %xmm1
    
    # Load x[col[r13]]
    movsd (%r9,%r14,8), %xmm2
    
    # Compute val[r13] * x[col[r13]]
    mulsd %xmm2, %xmm1
    
    # Add to accumulator: sum += val[r13] * x[col[r13]]
    addsd %xmm1, %xmm0
    
    # Move to next nonzero
    incq %r13
    jmp .L_elem_loop
    
.L_store_result:
    # Store y[row] = sum
    movsd %xmm0, (%r15,%r10,8)
    
    # Move to next row
    incq %r10
    jmp .L_row_loop
    
.L_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
