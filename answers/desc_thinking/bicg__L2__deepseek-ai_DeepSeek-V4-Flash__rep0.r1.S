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
    pxor %xmm0, %xmm0
    xorl %ecx, %ecx
1:
    cmpq %r15, %rcx
    jge 2f
    movsd %xmm0, (%r12,%rcx,8)
    incq %rcx
    jmp 1b
2:
    # Initialize q vector to zeros
    xorl %ecx, %ecx
3:
    cmpq %r14, %rcx
    jge 4f
    movsd %xmm0, (%rbx,%rcx,8)
    incq %rcx
    jmp 3b
4:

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
    movq %r9, %rax
    imulq %r15, %rax
    leaq (%r13,%rax,8), %rdx   # row pointer = A + i*m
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
    movsd (%r10), %xmm2     # r[i] - using the saved pointer in %r10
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
