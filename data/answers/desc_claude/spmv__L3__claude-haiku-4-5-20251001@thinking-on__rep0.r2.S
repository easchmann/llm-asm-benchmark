.section .text
.globl spmv

spmv:
    # Save callee-saved registers that we use
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Get y pointer from stack (argument 7, at rsp+32 after 3 pushes)
    movq 32(%rsp), %rax
    
    # Check if nrows > 0
    testq %rdi, %rdi
    jle .L_done
    
    # Initialize row counter
    xorq %r10, %r10
    
.L_row_loop:
    # Check if we've processed all rows
    cmpq %rdi, %r10
    jge .L_done
    
    # Load rowptr[row] and rowptr[row+1]
    movq (%rdx, %r10, 8), %r11
    movq 8(%rdx, %r10, 8), %r12
    
    # Initialize sum to 0
    xorpd %xmm0, %xmm0
    
    # Skip nnz loop for empty rows, but still store result
    cmpq %r12, %r11
    jge .L_store_result
    
    # Initialize index into col/val arrays
    movq %r11, %r13
    
.L_nnz_loop:
    # Check if we've processed all non-zeros in this row
    cmpq %r12, %r13
    jge .L_store_result
    
    # Load col[j]
    movq (%rcx, %r13, 8), %r14
    
    # Load val[j]
    movsd (%r8, %r13, 8), %xmm1
    
    # Load x[col[j]]
    movsd (%r9, %r14, 8), %xmm2
    
    # Accumulate: sum += val[j] * x[col[j]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Next non-zero
    incq %r13
    jmp .L_nnz_loop
    
.L_store_result:
    # Store y[row] = sum
    movsd %xmm0, (%rax, %r10, 8)
    
.L_next_row:
    # Next row
    incq %r10
    jmp .L_row_loop
    
.L_done:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    ret
