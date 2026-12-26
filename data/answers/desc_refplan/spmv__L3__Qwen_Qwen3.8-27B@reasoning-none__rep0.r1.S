    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols (not used)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   8(%rsp) = y

    # Save y pointer
    movq    8(%rsp), %r10        # r10 = y

    # rdi = nrows
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y

1:
    testq   %rdi, %rdi
    jle     3f

    # rdx points to rowptr[i]
    movq    (%rdx), %rax         # rax = rowptr[i] = k
    movq    8(%rdx), %rsi        # rsi = rowptr[i+1] = end

    # Initialize sum to 0.0
    xorpd   %xmm0, %xmm0

2:
    cmpq    %rsi, %rax
    jge     4f

    # col[k]: at rcx + 8*k
    movq    %rax, %r11
    shlq    $3, %r11             # r11 = k * 8
    movq    (%rcx, %r11), %r11   # r11 = col[k]

    # x[col[k]]: at r9 + 8*col[k]
    shlq    $3, %r11             # r11 = col[k] * 8
    movsd   (%r9, %r11), %xmm1   # xmm1 = x[col[k]]

    # val[k]: at r8 + 8*k
    movq    %rax, %r11
    shlq    $3, %r11             # r11 = k * 8
    movsd   (%r8, %r11), %xmm2   # xmm2 = val[k]

    # sum += val[k] * x[col[k]]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $1, %rax
    jmp     2b

4:
    movsd   %xmm0, (%r10)        # y[i] = sum

    addq    $8, %rdx             # advance rowptr
    addq    $8, %r10             # advance y
    decq    %rdi                 # next row
    jmp     1b

3:
    ret

    .size spmv, .-spmv
