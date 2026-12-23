.globl spmv
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols (unused)
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (passed on stack)
    
    movq 8(%rsp), %rax      # Load y from stack
    xorq %r10, %r10         # i = 0
    
.L_row_loop:
    cmpq %rdi, %r10         # Compare i with nrows
    jge .L_exit             # Exit if i >= nrows
    
    movq (%rdx,%r10,8), %r11 # r11 = rowptr[i]
    movq 8(%rdx,%r10,8), %r12 # r12 = rowptr[i+1]
    
    xorpd %xmm0, %xmm0      # s = 0.0
    
    movq %r11, %r13         # k = rowptr[i]
    
.L_nnz_loop:
    cmpq %r12, %r13         # Compare k with rowptr[i+1]
    jge .L_nnz_done         # Exit if k >= rowptr[i+1]
    
    movq (%rcx,%r13,8), %r14 # r14 = col[k]
    movsd (%r8,%r13,8), %xmm1 # xmm1 = val[k]
    movsd (%r9,%r14,8), %xmm2 # xmm2 = x[col[k]]
    
    mulsd %xmm2, %xmm1      # Multiply val[k] * x[col[k]]
    addsd %xmm1, %xmm0      # Add to accumulator
    
    incq %r13               # k++
    jmp .L_nnz_loop
    
.L_nnz_done:
    movsd %xmm0, (%rax,%r10,8) # y[i] = s
    
    incq %r10               # i++
    jmp .L_row_loop
    
.L_exit:
    ret
