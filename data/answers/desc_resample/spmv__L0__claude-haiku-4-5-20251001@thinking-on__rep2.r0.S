.globl spmv
spmv:
    pushq %rbx
    pushq %r12
    
    # Get y pointer from stack at [rsp+24]
    movq 24(%rsp), %r10
    
    # Initialize outer loop counter i = 0
    xorq %r11, %r11
    
.L_outer_loop:
    # Check if i >= nrows
    cmpq %rdi, %r11
    jge .L_end
    
    # Initialize sum to 0.0
    pxor %xmm0, %xmm0
    
    # Get rowptr[i] and rowptr[i+1]
    movq (%rdx,%r11,8), %rax
    movq 8(%rdx,%r11,8), %rbx
    
.L_inner_loop:
    # Check if k >= rowptr[i+1]
    cmpq %rbx, %rax
    jge .L_next_row
    
    # Get column index: col[k]
    movq (%rcx,%rax,8), %r12
    
    # Get value: val[k]
    movsd (%r8,%rax,8), %xmm1
    
    # Get vector element: x[col[k]]
    movsd (%r9,%r12,8), %xmm2
    
    # Multiply: val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    
    # Accumulate: s += val[k] * x[col[k]]
    addsd %xmm1, %xmm0
    
    # Increment k
    incq %rax
    jmp .L_inner_loop
    
.L_next_row:
    # Store y[i] = s
    movsd %xmm0, (%r10,%r11,8)
    
    # Increment i
    incq %r11
    jmp .L_outer_loop
    
.L_end:
    popq %r12
    popq %rbx
    retq
