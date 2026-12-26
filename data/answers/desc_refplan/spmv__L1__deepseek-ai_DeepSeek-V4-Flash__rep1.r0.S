    .text
    .globl spmv
    .type spmv, @function
spmv:
    # System V calling convention:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # 7th arg (y) is on stack at 8(%rsp)
    movq    8(%rsp), %r10       # r10 = y pointer

    # rdi = row index counter (nrows)
    # rdx = current rowptr pointer (advances 8 per row)
    # r10 = current y pointer (advances 8 per row)

.Lrow_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Load current row's start and end indices
    movq    (%rdx), %rax        # k = rowptr[i]
    movq    8(%rdx), %rsi       # end = rowptr[i+1]

    # Initialize sum to 0.0
    xorpd   %xmm0, %xmm0

    # Check for empty row
    cmpq    %rax, %rsi
    je      .Lstore

.Linner_loop:
    # r11 = col[k]
    movq    (%rcx,%rax,8), %r11
    # load val[k]
    movsd   (%r8,%rax,8), %xmm1
    # multiply by x[col[k]]
    mulsd   (%r9,%r11,8), %xmm1
    # add to sum
    addsd   %xmm1, %xmm0

    incq    %rax
    cmpq    %rsi, %rax
    jl      .Linner_loop

.Lstore:
    movsd   %xmm0, (%r10)       # *y = sum
    addq    $8, %rdx             # rowptr++
    addq    $8, %r10             # y++
    decq    %rdi                 # row counter--
    jmp     .Lrow_loop

.Ldone:
    ret
    .size spmv, .-spmv
