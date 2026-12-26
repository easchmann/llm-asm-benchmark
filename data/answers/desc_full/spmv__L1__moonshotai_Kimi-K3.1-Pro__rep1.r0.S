    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Arguments:
    #   rdi = nrows, rsi = ncols (unused), rdx = rowptr
    #   rcx = col, r8 = val, r9 = x, 8(%rsp) = y
    movq    8(%rsp), %r10

    testq   %rdi, %rdi
    jle     .Ldone

.Lrow_loop:
    movq    (%rdx), %r11          # k = rowptr[i]
    movq    8(%rdx), %rsi         # end = rowptr[i + 1]
    xorpd   %xmm0, %xmm0          # sum = 0.0

    cmpq    %rsi, %r11
    jge     .Lstore_row            # empty row

.Lnonzero_loop:
    movq    (%rcx,%r11,8), %rax   # column index
    movsd   (%r8,%r11,8), %xmm1   # val[k]
    mulsd   (%r9,%rax,8), %xmm1   # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0

    incq    %r11
    cmpq    %rsi, %r11
    jl      .Lnonzero_loop

.Lstore_row:
    movsd   %xmm0, (%r10)
    addq    $8, %r10               # advance y
    addq    $8, %rdx               # advance rowptr
    decq    %rdi
    jne     .Lrow_loop

.Ldone:
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
