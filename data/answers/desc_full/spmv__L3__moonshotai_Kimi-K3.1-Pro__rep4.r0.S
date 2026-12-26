    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Arguments:
    #   rdi = nrows, rsi = ncols (unused), rdx = rowptr
    #   rcx = col, r8 = val, r9 = x, 8(%rsp) = y
    movq    8(%rsp), %r10

.Lspmv_row:
    movq    (%rdx), %r11            # j = rowptr[i]
    movq    8(%rdx), %rsi           # end = rowptr[i + 1]
    addq    $8, %rdx
    xorpd   %xmm0, %xmm0            # sum = 0.0

    cmpq    %rsi, %r11
    jge     .Lspmv_store            # Also handles empty rows

    .p2align 4
.Lspmv_nonzero:
    movq    (%rcx,%r11,8), %rax     # column index
    movsd   (%r8,%r11,8), %xmm1     # val[j]
    mulsd   (%r9,%rax,8), %xmm1     # val[j] * x[col[j]]
    addsd   %xmm1, %xmm0

    incq    %r11
    cmpq    %rsi, %r11
    jl      .Lspmv_nonzero

.Lspmv_store:
    movsd   %xmm0, (%r10)
    addq    $8, %r10
    decq    %rdi
    jne     .Lspmv_row

    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
