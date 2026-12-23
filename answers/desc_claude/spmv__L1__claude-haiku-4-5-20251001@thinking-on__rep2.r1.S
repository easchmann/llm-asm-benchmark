.globl spmv
spmv:
    pushq %r12
    pushq %r13
    
    # Load y pointer from stack (7th parameter)
    movq 24(%rsp), %rax
    
    # Early exit if nrows <= 0
    testq %rdi, %rdi
    jz .done
    
    # Initialize row counter
    xorq %r10, %r10
    
.row_loop:
    # Check if we've processed all rows
    cmpq %rdi, %r10
    jge .done
    
    # Load row start and end indices from rowptr
    movq (%rdx, %r10, 8), %r11        # rowptr[i]
    movq 8(%rdx, %r10, 8), %r12       # rowptr[i+1]
    
    # Initialize accumulator for this row
    xorpd %xmm0, %xmm0
    
    # Skip inner loop if row is empty
    cmpq %r12, %r11
    jge .store_result
    
.element_loop:
    # Check if we've processed all elements in this row
    cmpq %r12, %r11
    jge .store_result
    
    # Load column index
    movq (%rcx, %r11, 8), %r13
    
    # Load val[k] and x[col[k]]
    movsd (%r8, %r11, 8), %xmm1
    movsd (%r9, %r13, 8), %xmm2
    
    # Accumulate: xmm0 += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Move to next element in row
    incq %r11
    jmp .element_loop
    
.store_result:
    # Store y[i]
    movsd %xmm0, (%rax, %r10, 8)
    
    # Move to next row
    incq %r10
    jmp .row_loop
    
.done:
    popq %r13
    popq %r12
    ret
