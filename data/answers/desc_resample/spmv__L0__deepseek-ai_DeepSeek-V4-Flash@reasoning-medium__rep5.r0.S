    .globl spmv
    .text
spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # y is at 8(%rsp)
    movq 8(%rsp), %r10          # r10 = y

    # save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    xorl %r12d, %r12d           # i = 0
.Lrow_loop:
    cmpq %r12, %rdi             # i < nrows ?
    jle .Lrow_loop_end          # if i >= nrows, exit

    # start = rowptr[i], end = rowptr[i+1]
    movq (%rdx,%r12,8), %r14
    movq 8(%rdx,%r12,8), %r15

    xorpd %xmm0, %xmm0          # sum = 0.0
    movq %r14, %r13             # k = start

.Linner_loop:
    cmpq %r15, %r13             # k < end ?
    jge .Linner_loop_end

    movsd (%r8,%r13,8), %xmm1   # val[k]
    movq (%rcx,%r13,8), %r11    # col[k]
    movsd (%r9,%r11,8), %xmm2   # x[col[k]]
    mulsd %xmm2, %xmm1          # val[k] * x[col[k]]
    addsd %xmm1, %xmm0          # sum += product

    incq %r13
    jmp .Linner_loop

.Linner_loop_end:
    movsd %xmm0, (%r10,%r12,8)  # y[i] = sum
    incq %r12
    jmp .Lrow_loop

.Lrow_loop_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
