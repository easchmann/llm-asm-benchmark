.globl spmv
.align 16
spmv:
    # Arguments (System V x86-64 calling convention):
    # rdi = nrows
    # rsi = ncols (not used)
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (passed on stack)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    
    # Get y pointer from stack (at [rbp+16] after pushes)
    movq 16(%rbp), %rax
    
    # Check if nrows <= 0
    testq %rdi, %rdi
    jle .Ldone
    
    xorq %r10, %r10  # i = 0 (row counter)
    
.Lrow_loop:
    cmpq %rdi, %r10  # if i >= nrows, done
    jge .Ldone
    
    # Get row boundaries: rowptr[i] and rowptr[i+1]
    movq (%rdx,%r10,8), %r11        # r11 = rowptr[i]
    movq 8(%rdx,%r10,8), %r12       # r12 = rowptr[i+1]
    
    # Initialize y[i] = 0.0
    pxor %xmm0, %xmm0
    
    # Check if row is empty
    cmpq %r12, %r11
    jge .Lstore_result
    
    # Inner loop over nonzeros in this row
.Lnnz_loop:
    cmpq %r12, %r11
    jge .Lstore_result
    
    # Get column index: col[j]
    movq (%rcx,%r11,8), %r13
    
    # Load val[j]
    movsd (%r8,%r11,8), %xmm1
    
    # Load x[col[j]]
    movsd (%r9,%r13,8), %xmm2
    
    # Multiply and accumulate: xmm0 += xmm1 * xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .Lnnz_loop
    
.Lstore_result:
    # Store y[i] = xmm0
    movsd %xmm0, (%rax,%r10,8)
    
    incq %r10
    jmp .Lrow_loop
    
.Ldone:
    popq %r13
    popq %r12
    popq %rbp
    ret
