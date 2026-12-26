    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    # System V args: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
    #                r8=val, r9=x, y on stack at 8(%rsp)
    movq    8(%rsp), %r10              # r10 = y (7th argument)

    testq   %rdi, %rdi
    jle     .Lret                      # nothing to do (nrows >= 1 per spec)

.Lrow:                                 # one iteration per row i; rdi = rows left
    movq    (%rdx), %rax               # rax = k   = rowptr[i]
    movq    8(%rdx), %rsi              # rsi = end = rowptr[i+1]  (ncols not needed)
    vxorpd  %xmm0, %xmm0, %xmm0        # sum = 0.0
    cmpq    %rsi, %rax
    jge     .Lstore                    # empty row: y[i] = 0.0

.Linner:                               # sum over k = rowptr[i] .. rowptr[i+1]-1
    movq    (%rcx,%rax,8), %r11        # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1        # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1 # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0        # sum += val[k] * x[col[k]]
    addq    $1, %rax                   # k++
    cmpq    %rsi, %rax
    jl      .Linner

.Lstore:
    vmovsd  %xmm0, (%r10)              # y[i] = sum
    addq    $8, %rdx                   # rowptr -> &rowptr[i+1]
    addq    $8, %r10                   # y -> &y[i+1]
    subq    $1, %rdi                   # rows remaining--
    jne     .Lrow

.Lret:
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
