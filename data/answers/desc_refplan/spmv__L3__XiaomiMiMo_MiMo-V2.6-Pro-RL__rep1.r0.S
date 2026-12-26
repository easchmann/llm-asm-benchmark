    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4
spmv:
    # Arguments (System V):
    #   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
    #   r8  = val,   r9  = x,      8(%rsp) = y
    movq    8(%rsp), %r10          # r10 = y (points at y[i])

    .p2align 4
.Lrow:
    movq    (%rdx), %rax           # rax = k = rowptr[i]
    movq    8(%rdx), %r11          # r11 = end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0    # sum = 0.0
    cmpq    %r11, %rax
    jge     .Lstore                # empty row -> store 0.0

    .p2align 4
.Lnz:
    movq    (%rcx,%rax,8), %rsi    # rsi = col[k]
    vmovsd  (%r9,%rsi,8), %xmm1    # xmm1 = x[col[k]]
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0    # sum += product (in order of k)
    addq    $1, %rax               # k++
    cmpq    %r11, %rax
    jl      .Lnz

.Lstore:
    vmovsd  %xmm0, (%r10)          # y[i] = sum
    addq    $8, %rdx               # advance rowptr pointer
    addq    $8, %r10               # advance y pointer
    subq    $1, %rdi               # nrows--
    jg      .Lrow

    ret

    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
