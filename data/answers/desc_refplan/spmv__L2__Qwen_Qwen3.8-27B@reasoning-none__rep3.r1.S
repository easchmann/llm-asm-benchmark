    .globl spmv
    .text
    .p2align 4
    .type spmv, @function
spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y

    movq  8(%rsp), %r10        # y pointer

    # rdi = row counter
    # rdx = rowptr pointer (advances by 8 per row)
    # r10 = y pointer (advances by 8 per row)

row_loop:
    testq %rdi, %rdi
    jle   .Ldone

    # k = rowptr[i], end = rowptr[i+1]
    movq  (%rdx), %rax          # rax = rowptr[i] = k
    movq  8(%rdx), %rsi         # rsi = rowptr[i+1] = end

    # sum = 0.0
    xorpd %xmm0, %xmm0

    inner_loop:
    cmpq  %rax, %rsi
    jge   .Lstore_row

    # col_idx = col[k]
    leaq  (%rcx,%rax,8), %r11   # &col[k]
    movq  (%r11), %r11          # r11 = col[k]

    # sum += val[k] * x[col_idx]
    leaq  (%r8,%rax,8), %r12    # &val[k]
    movsd (%r12), %xmm1         # xmm1 = val[k]
    leaq  (%r9,%r11,8), %r13    # &x[col_idx]
    movsd (%r13), %xmm2         # xmm2 = x[col_idx]
    mulsd %xmm2, %xmm1          # xmm1 = val[k] * x[col_idx]
    addsd %xmm1, %xmm0          # sum += ...

    incq  %rax
    jmp   inner_loop

.Lstore_row:
    movsd %xmm0, (%r10)         # y[i] = sum

    addq  $8, %rdx              # rowptr += 1 (in bytes)
    addq  $8, %r10              # y += 1 (in bytes)
    decq  %rdi
    jmp   row_loop

.Ldone:
    ret
    .size spmv, .-spmv
