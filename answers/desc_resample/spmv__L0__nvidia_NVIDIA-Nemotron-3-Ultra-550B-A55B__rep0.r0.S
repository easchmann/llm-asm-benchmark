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
    # y   = 8(%rsp)  (7th argument on stack)

    movq    8(%rsp), %r10          # r10 = y (output vector)

    testq   %rdi, %rdi
    jz      .Lend

.Louter_loop:
    movq    (%rdx), %rsi           # rsi = rowptr[i]   (start index)
    movq    8(%rdx), %r11          # r11 = rowptr[i+1] (end index)
    addq    $8, %rdx               # advance rowptr pointer for next row

    xorpd   %xmm0, %xmm0           # accumulator 0
    xorpd   %xmm1, %xmm1           # accumulator 1

    cmpq    %rsi, %r11
    jle     .Linner_done           # skip if row is empty

.Linner_loop:
    # Process first element
    movq    (%rcx,%rsi,8), %rax    # rax = col[k]
    movsd   (%r8,%rsi,8), %xmm2    # xmm2 = val[k]
    movsd   (%r9,%rax,8), %xmm3    # xmm3 = x[col[k]]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0

    incq    %rsi
    cmpq    %rsi, %r11
    jle     .Linner_done

    # Process second element
    movq    (%rcx,%rsi,8), %rax
    movsd   (%r8,%rsi,8), %xmm2
    movsd   (%r9,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    incq    %rsi
    cmpq    %rsi, %r11
    jl      .Linner_loop

.Linner_done:
    addsd   %xmm1, %xmm0           # combine partial sums
    movsd   %xmm0, (%r10)          # y[i] = sum
    addq    $8, %r10               # advance y pointer

    decq    %rdi
    jnz     .Louter_loop

.Lend:
    ret

.size spmv, .-spmv
