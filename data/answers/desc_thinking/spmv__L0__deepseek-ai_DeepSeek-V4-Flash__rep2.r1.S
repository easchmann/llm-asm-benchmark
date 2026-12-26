    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols (unused directly)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rbp) = y

    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load y pointer from stack
    movq 16(%rbp), %r11      # y

    xorl %r14d, %r14d        # i = 0
.Lrow_loop:
    cmpq %rdi, %r14
    jge .Ldone

    # k = rowptr[i]
    movq (%rdx,%r14,8), %r13
    # end = rowptr[i+1]
    movq 8(%rdx,%r14,8), %r12

    # s = 0.0
    xorpd %xmm0, %xmm0

    cmpq %r12, %r13
    jge .Lstore              # empty row

.Lloop_k:
    cmpq %r12, %r13
    jge .Lstore

    # load col[k] (long)
    movq (%rcx,%r13,8), %rax
    # load x[col[k]]
    movsd (%r9,%rax,8), %xmm1
    # load val[k]
    movsd (%r8,%r13,8), %xmm2
    # s += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r13
    jmp .Lloop_k

.Lstore:
    # y[i] = s
    movsd %xmm0, (%r11,%r14,8)

    incq %r14
    jmp .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spmv, .-spmv
