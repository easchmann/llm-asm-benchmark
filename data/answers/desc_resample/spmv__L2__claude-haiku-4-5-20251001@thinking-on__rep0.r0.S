.globl spmv
spmv:
    push %r12
    push %r13
    
    movq 24(%rsp), %r10  # r10 = y pointer
    xorq %r11, %r11     # r11 = i = 0 (row counter)
    
loop_rows:
    cmpq %rdi, %r11     # if i >= nrows, done
    jge end_rows
    
    pxor %xmm0, %xmm0   # xmm0 = 0 (accumulator for y[i])
    
    # Get row range: rowptr[i] and rowptr[i+1]
    movq (%rdx,%r11,8), %r12       # r12 = rowptr[i]
    movq 8(%rdx,%r11,8), %r13      # r13 = rowptr[i+1]
    
    cmpq %r13, %r12     # if rowptr[i] >= rowptr[i+1], row is empty
    jge end_nnz
    
loop_nnz:
    # Load column index col[j]
    movq (%rcx,%r12,8), %r14
    
    # Load val[j]
    movsd (%r8,%r12,8), %xmm1
    
    # Load x[col[j]]
    movsd (%r9,%r14,8), %xmm2
    
    # y[i] += val[j] * x[col[j]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r12
    cmpq %r13, %r12     # if j < rowptr[i+1], continue
    jl loop_nnz
    
end_nnz:
    # Store y[i] = accumulator
    movsd %xmm0, (%r10,%r11,8)
    
    incq %r11
    jmp loop_rows
    
end_rows:
    pop %r13
    pop %r12
    ret
