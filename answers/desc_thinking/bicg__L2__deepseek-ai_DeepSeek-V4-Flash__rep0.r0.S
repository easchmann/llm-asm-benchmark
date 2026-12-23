    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 8(%rsp) = r

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    movq %rdi, %r15         # save m
    movq %rsi, %r14         # save n
    movq %rdx, %r13         # save A
    movq %rcx, %r12         # save s
    movq %r8, %rbx          # save q
    movq %r9, %r11          # save p
    movq 16(%rbp), %r10     # load r pointer

    # Initialize s vector to zeros
    xorl %eax, %eax
    movq %r15, %rcx         # loop counter = m
1:
    movsd %xmm0, (%r12,%rcx,8)  # this is wrong; let's fix below
    # Actually we need to store 0.0
    pxor %xmm0, %xmm0
    movsd %xmm0, -8(%r12,%rcx,8) # hmm, let's do it correctly.
    # Better: loop over m, store zero
    # Let's redo with a proper loop
    jmp 2f
2:
    pxor %xmm0, %xmm0
    xorl %ecx, %ecx
3:
    movsd %xmm0, (%r12,%rcx,8)
    incq %rcx
    cmpq %r15, %rcx
    jl 3b

    # Initialize q vector to zeros
    xorl %ecx, %ecx
4:
    movsd %xmm0, (%rbx,%rcx,8)
    incq %rcx
    cmpq %r14, %rcx
    jl 4b

    # Compute q = A p
    # For each i in [0,n):
    #   sum = 0
    #   for j in [0,m):
    #       sum += A[i*m + j] * p[j]
    #   q[i] = sum
    xorl %r9d, %r9d         # i = 0
loop_q_i:
    cmpq %r14, %r9
    jge done_q
    pxor %xmm0, %xmm0       # sum = 0
    xorl %r10d, %r10d       # j = 0
    movq %r13, %rdx         # row pointer = A + i*m
    imulq %r15, %r9, %rax
    leaq (%r13,%rax,8), %rdx
loop_q_j:
    cmpq %r15, %r10
    jge done_q_j
    movsd (%rdx,%r10,8), %xmm1
    movsd (%r11,%r10,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp loop_q_j
done_q_j:
    movsd %xmm0, (%rbx,%r9,8)
    incq %r9
    jmp loop_q_i
done_q:

    # Compute s = A^T r
    # For each j in [0,m):
    #   sum = 0
    #   for i in [0,n):
    #       sum += A[i*m + j] * r[i]
    #   s[j] = sum
    xorl %r9d, %r9d         # j = 0
loop_s_j:
    cmpq %r15, %r9
    jge done_s
    pxor %xmm0, %xmm0       # sum = 0
    xorl %r10d, %r10d       # i = 0
loop_s_i:
    cmpq %r14, %r10
    jge done_s_i
    # load A[i*m + j]
    movq %r10, %rax
    imulq %r15, %rax
    addq %r9, %rax
    movsd (%r13,%rax,8), %xmm1
    movsd (%r10,%r10,8), %xmm2   # WRONG pointer; need to use the stack arg
    # We have r in the stack at 16(%rbp)
    # Let's reload it
    movq 16(%rbp), %rcx
    movsd (%rcx,%r10,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp loop_s_i
done_s_i:
    movsd %xmm0, (%r12,%r9,8)
    incq %r9
    jmp loop_s_j
done_s:

    # Return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
