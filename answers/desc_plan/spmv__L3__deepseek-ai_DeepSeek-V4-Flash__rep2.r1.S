.section .text
.globl spmv
spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Arguments:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8 = val, r9 = x, stack arg: y at 8(%rsp) after pushes
    
    movq 8(%rsp), %rbx        # y pointer
    xorl %eax, %eax           # row index = 0

.Lrow_loop:
    cmpq %rdi, %rax
    jge .Ldone

    # Load start = rowptr[rax], end = rowptr[rax+1]
    movq (%rdx,%rax,8), %r13  # start
    movq 8(%rdx,%rax,8), %r14 # end

    cmpq %r13, %r14
    jne .Lprocess_row

    # Empty row: y[rax] = 0.0
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .Lrow_loop

.Lprocess_row:
    # Initialize accumulator to 0
    vxorpd %xmm0, %xmm0, %xmm0
    
    # Scalar loop over nonzeros k = start to end-1
    movq %r13, %r11           # k = start

.Lscalar_loop:
    cmpq %r14, %r11
    jge .Lscalar_done

    # Load val[k]
    movsd (%r8,%r11,8), %xmm1
    # Load col[k] as index
    movq (%rcx,%r11,8), %rsi
    # Load x[col[k]]
    movsd (%r9,%rsi,8), %xmm2
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r11
    jmp .Lscalar_loop

.Lscalar_done:
    # Store result to y[rax]
    movsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .Lrow_loop

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
