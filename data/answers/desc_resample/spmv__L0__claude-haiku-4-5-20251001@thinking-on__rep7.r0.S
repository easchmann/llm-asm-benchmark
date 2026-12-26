.globl spmv
.align 16
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # 16(%rbp) = y (after setup)
    
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    
    # Get y pointer from stack argument
    movq 16(%rbp), %r10
    
    # Initialize outer loop counter i = 0
    xorq %r11, %r11
    
.Louter_loop:
    cmpq %rdi, %r11         # if i >= nrows
    jge .Ldone
    
    # Initialize accumulator s = 0.0
    xorpd %xmm0, %xmm0
    
    # Load rowptr[i] into rax (start index)
    movq (%rdx,%r11,8), %rax
    
    # Load rowptr[i+1] into rbx (end index)
    movq 8(%rdx,%r11,8), %rbx
    
    # Check if row is empty
    cmpq %rbx, %rax
    jge .Lstore_y
    
.Linner_loop:
    # Load col[k] into r12 (column index)
    movq (%rcx,%rax,8), %r12
    
    # Load val[k] into xmm1
    movsd (%r8,%rax,8), %xmm1
    
    # Load x[col[k]] into xmm2
    movsd (%r9,%r12,8), %xmm2
    
    # Multiply val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    
    # Add to accumulator: s += val[k] * x[col[k]]
    addsd %xmm1, %xmm0
    
    # Increment k
    incq %rax
    
    # Check if k < rowptr[i+1]
    cmpq %rbx, %rax
    jl .Linner_loop
    
.Lstore_y:
    # Store y[i] = s
    movsd %xmm0, (%r10,%r11,8)
    
    # Increment i
    incq %r11
    jmp .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    
    # Restore frame pointer and return
    leave
    ret
