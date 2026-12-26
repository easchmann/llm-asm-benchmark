.globl spmv
spmv:
    # Load y pointer from stack (7th argument)
    movq    8(%rsp), %r10

    # rdi = nrows (row counter)
    # rdx = rowptr pointer (advances by 8 per row)
    # r10 = y pointer (advances by 8 per row)

.Lrow_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Load k = rowptr[i], end = rowptr[i+1]
    movq    (%rdx), %rax        # k
    movq    8(%rdx), %rsi       # end

    # sum = 0.0
    xorpd   %xmm0, %xmm0

    cmpq    %rsi, %rax
    jge     .Lstore_row         # empty row

.Lnonzero_loop:
    # col[k] index
    movq    (%rcx,%rax,8), %r11
    # val[k]
    movsd   (%r8,%rax,8), %xmm1
    # x[col[k]]
    mulsd   (%r9,%r11,8), %xmm1
    # sum += val[k] * x[col[k]]
    addsd   %xmm1, %xmm0

    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lnonzero_loop

.Lstore_row:
    movsd   %xmm0, (%r10)

    # Advance rowptr, y; decrement row count
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    ret
