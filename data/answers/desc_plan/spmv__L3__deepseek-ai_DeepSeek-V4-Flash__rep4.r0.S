.globl spmv

spmv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load y pointer from stack
    movq 16(%rbp), %r10    # r10 = y

    # Move base pointers into callee-saved registers
    movq %rcx, %r14        # r14 = col
    movq %r8, %r15         # r15 = val
    # rdx = rowptr
    # r9  = x

    # Initialize row index i = 0
    xorq %r12, %r12

outer_loop:
    cmpq %rdi, %r12
    jge done

    # start = rowptr[i]
    movq (%rdx,%r12,8), %r13

    # end = rowptr[i+1]
    leaq 1(%r12), %rax
    movq (%rdx,%rax,8), %rbx

    cmpq %r13, %rbx
    je empty_row

    # Inner loop: j = start to end-1
    movq %r13, %rcx        # rcx = j = start
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0.0

inner_loop:
    cmpq %rbx, %rcx
    jge inner_done

    # load col[j]
    movq (%r14,%rcx,8), %rax

    # load val[j]
    movsd (%r15,%rcx,8), %xmm1

    # load x[col[j]]
    movsd (%r9,%rax,8), %xmm2

    # multiply and accumulate (scalar)
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp inner_loop

inner_done:
    # store result in y[i]
    movsd %xmm0, (%r10,%r12,8)
    incq %r12
    jmp outer_loop

empty_row:
    # y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%r12,8)
    incq %r12
    jmp outer_loop

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
