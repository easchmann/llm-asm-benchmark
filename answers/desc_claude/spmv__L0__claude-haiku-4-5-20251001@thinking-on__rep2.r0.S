.globl spmv
.text
spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols (unused)
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (before any pushes)
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    # Load y pointer from stack (now at rsp+24)
    movq 24(%rsp), %r10
    
    # Initialize i = 0
    xorq %r11, %r11
    
outer_loop:
    # Check if i >= nrows
    cmpq %rdi, %r11
    jge done
    
    # Initialize sum s = 0.0
    xorpd %xmm0, %xmm0
    
    # k = rowptr[i]
    movq (%rdx,%r11,8), %rax
    
    # kend = rowptr[i+1]
    movq 8(%rdx,%r11,8), %r12
    
    # Check if row is empty
    cmpq %r12, %rax
    jge store_result
    
inner_loop:
    # Load column index col[k]
    movq (%rcx,%rax,8), %r13
    
    # Load value val[k]
    movsd (%r8,%rax,8), %xmm1
    
    # Multiply by x[col[k]]
    mulsd (%r9,%r13,8), %xmm1
    
    # Add to accumulator
    addsd %xmm1, %xmm0
    
    # Increment k
    incq %rax
    
    # Loop if k < kend
    cmpq %r12, %rax
    jl inner_loop
    
store_result:
    # Store y[i] = s
    movsd %xmm0, (%r10,%r11,8)
    
    # Increment i
    incq %r11
    jmp outer_loop
    
done:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    ret
