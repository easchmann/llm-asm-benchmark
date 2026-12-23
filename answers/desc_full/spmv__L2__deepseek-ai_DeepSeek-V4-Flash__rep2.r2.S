    .text
    .globl spmv
spmv:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y (before any pushes)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    
    # y is at 8 + 24 = 32(%rsp) after 3 pushes
    movq 32(%rsp), %r10    # Load y pointer
    
    # Initialize row loop
    xorl %eax, %eax        # i = 0
    
.Lrow_loop:
    cmpq %rax, %rdi
    jle .Ldone             # if i >= nrows, done
    
    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx,%rax,8), %r11    # start = rowptr[i]
    movq 8(%rdx,%rax,8), %r12   # end = rowptr[i+1]
    
    # Check if empty row
    cmpq %r12, %r11
    jge .Lempty_row            # if start >= end, store 0
    
    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0
    
    # Loop over nonzeros in row
    movq %r11, %rbx            # k = start
    
.Lnz_loop:
    cmpq %r12, %rbx
    jge .Lstore_row            # if k >= end, store result
    
    # Load col[k], val[k], x[col[k]]
    movq (%rcx,%rbx,8), %r13   # j = col[k]
    movsd (%r8,%rbx,8), %xmm1  # a = val[k]
    movsd (%r9,%r13,8), %xmm2  # xj = x[j]
    
    # Accumulate: sum += a * xj
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rbx
    jmp .Lnz_loop
    
.Lstore_row:
    movsd %xmm0, (%r10,%rax,8)  # y[i] = sum
    jmp .Lnext_row
    
.Lempty_row:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax,8)  # y[i] = 0.0
    
.Lnext_row:
    incq %rax
    jmp .Lrow_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret
