    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # 16(%rbp) = y (7th argument on stack)
    movq 16(%rbp), %r10          # r10 = y

    xorq %r11, %r11              # i = 0

.Lrow_loop:
    cmpq %rdi, %r11              # i >= nrows?
    jge .Ldone

    movq (%rdx,%r11,8), %r12     # start = rowptr[i]
    movq 8(%rdx,%r11,8), %r13    # end   = rowptr[i+1]
    movq %r13, %r14
    subq %r12, %r14              # count = end - start

    testq %r14, %r14
    jnz .Lrow_nonzero

    # empty row: y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%r11,8)
    incq %r11
    jmp .Lrow_loop

.Lrow_nonzero:
    # val_ptr = val + start
    leaq (%r8,%r12,8), %r15
    # col_ptr = col + start
    leaq (%rcx,%r12,8), %rbx

    xorpd %xmm0, %xmm0           # sum = 0.0
    xorq %rsi, %rsi              # k = 0

.Linner_loop:
    cmpq %r14, %rsi              # k >= count?
    jge .Lrow_done

    movsd (%r15,%rsi,8), %xmm1   # val[k]
    movq (%rbx,%rsi,8), %rax     # col[k]
    movsd (%r9,%rax,8), %xmm2    # x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rsi
    jmp .Linner_loop

.Lrow_done:
    movsd %xmm0, (%r10,%r11,8)   # y[i] = sum
    incq %r11
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
