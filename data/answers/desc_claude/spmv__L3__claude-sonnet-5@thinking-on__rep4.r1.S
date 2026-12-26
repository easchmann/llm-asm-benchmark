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
    # y is on the stack at 8(%rsp)

    pushq %r13
    pushq %r14
    pushq %r15

    movq 32(%rsp), %r10        # r10 = y (adjusted for 3 pushes)

    xorq %r11, %r11           # r11 = i = 0
    movq (%rdx), %r13         # r13 = start = rowptr[0]

.Lrow_loop:
    cmpq %rdi, %r11
    jge .Ldone

    movq 8(%rdx,%r11,8), %r14 # r14 = end = rowptr[i+1]
    xorpd %xmm0, %xmm0        # sum = 0.0
    movq %r13, %r15           # r15 = j = start

.Lnz_loop:
    cmpq %r14, %r15
    jge .Lstore

    movq (%rcx,%r15,8), %rax  # rax = col[j]
    movsd (%r8,%r15,8), %xmm1 # xmm1 = val[j]
    mulsd (%r9,%rax,8), %xmm1 # xmm1 = val[j] * x[col[j]]
    addsd %xmm1, %xmm0        # sum += xmm1

    incq %r15
    jmp .Lnz_loop

.Lstore:
    movsd %xmm0, (%r10,%r11,8) # y[i] = sum

    movq %r14, %r13            # next row's start = this row's end
    incq %r11
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    ret

    .size spmv, .-spmv
