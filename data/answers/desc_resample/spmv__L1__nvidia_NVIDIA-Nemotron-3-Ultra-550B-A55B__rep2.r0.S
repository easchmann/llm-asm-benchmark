.text
.globl spmv
.type spmv, @function
spmv:
    # rdi = nrows
    # rsi = ncols (unused)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 7th argument y at 8(%rsp)

    movq    8(%rsp), %r10           # y pointer
    testq   %rdi, %rdi
    jz      .Ldone

.Lrow_loop:
    movq    (%rdx), %rax            # start = rowptr[i]
    movq    8(%rdx), %r11           # end   = rowptr[i+1]
    addq    $8, %rdx                # advance rowptr for next row
    subq    %rax, %r11              # count = end - start
    jz      .Lzero_row

    xorpd   %xmm0, %xmm0            # accumulator = 0.0

    cmpq    $2, %r11
    jl      .Linner_scalar

.Linner_vector:
    # Process two nonzeros per iteration
    movq    (%rcx,%rax,8), %rsi     # col[k]
    movsd   (%r8,%rax,8), %xmm1     # val[k]
    movsd   (%r9,%rsi,8), %xmm2     # x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    movq    8(%rcx,%rax,8), %rsi    # col[k+1]
    movsd   8(%r8,%rax,8), %xmm1    # val[k+1]
    movsd   (%r9,%rsi,8), %xmm2     # x[col[k+1]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $2, %rax
    subq    $2, %r11
    cmpq    $2, %r11
    jge     .Linner_vector

.Linner_scalar:
    testq   %r11, %r11
    jz      .Linner_done
    movq    (%rcx,%rax,8), %rsi
    movsd   (%r8,%rax,8), %xmm1
    movsd   (%r9,%rsi,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $1, %rax
    decq    %r11
    jmp     .Linner_scalar

.Linner_done:
    movsd   %xmm0, (%r10)           # store y[i]
    addq    $8, %r10
    decq    %rdi
    jnz     .Lrow_loop
    ret

.Lzero_row:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10)
    addq    $8, %r10
    decq    %rdi
    jnz     .Lrow_loop
    ret

.Ldone:
    ret

.size spmv, .-spmv
