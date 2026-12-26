.globl spmv
.align 16
spmv:
    # Save callee-saved registers
    push %r12
    push %r13
    
    # Load y pointer from stack (7th argument)
    # Stack layout after 2 pushes: [rsp]=r13, [rsp+8]=r12, [rsp+16]=ret_addr, [rsp+24]=y
    mov 24(%rsp), %r10
    
    # r11 = row index (caller-saved, safe to use)
    xor %r11, %r11
    
.loop_rows:
    # Check if we've processed all rows
    cmp %rdi, %r11
    jge .done
    
    # Initialize accumulator for this row's dot product
    pxor %xmm0, %xmm0
    
    # Load start and end indices for row i
    mov (%rdx, %r11, 8), %r12          # r12 = rowptr[i]
    mov 8(%rdx, %r11, 8), %r13         # r13 = rowptr[i+1]
    
.loop_nnz:
    # Check if we've processed all nonzeros in this row
    cmp %r13, %r12
    jge .end_row
    
    # Get column index: col[r12]
    mov (%rcx, %r12, 8), %rax
    
    # Compute y[i] += val[r12] * x[col[r12]]
    movsd (%r8, %r12, 8), %xmm1       # xmm1 = val[r12]
    movsd (%r9, %rax, 8), %xmm2       # xmm2 = x[col[r12]]
    mulsd %xmm2, %xmm1                # xmm1 = val[r12] * x[col[r12]]
    addsd %xmm1, %xmm0                # xmm0 += product
    
    # Move to next nonzero in row
    inc %r12
    jmp .loop_nnz
    
.end_row:
    # Store result: y[i] = xmm0
    movsd %xmm0, (%r10, %r11, 8)
    
    # Move to next row
    inc %r11
    jmp .loop_rows
    
.done:
    # Restore callee-saved registers
    pop %r13
    pop %r12
    ret
