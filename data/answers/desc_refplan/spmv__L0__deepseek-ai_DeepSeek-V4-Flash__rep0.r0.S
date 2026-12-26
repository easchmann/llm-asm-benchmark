    .text
    .globl spmv

spmv:
    # Load y pointer from stack (7th argument)
    movq    8(%rsp), %r10

    # rdi = nrows, rdx = rowptr, r10 = y
    # We will use:
    #   rdi = remaining row count
    #   rdx = pointer to current rowptr[i]
    #   r10 = pointer to y[i]
    #   rax = current k (index into col/val)
    #   rsi = end position (rowptr[i+1])
    #   r11 = temporary for column index
    #   xmm0 = row sum
    #   xmm1 = temporary

row_loop:
    testq   %rdi, %rdi          # if nrows == 0, done
    jz      .Ldone

    # Load k = rowptr[i] and end = rowptr[i+1]
    movq    (%rdx), %rax        # k = rowptr[i]
    movq    8(%rdx), %rsi       # end = rowptr[i+1]

    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0

    cmpq    %rsi, %rax          # if k >= end, skip inner loop
    jge     .Lstore

.inner_loop:
    # Load col[k]
    movq    (%rcx,%rax,8), %r11  # r11 = col[k]
    # Load val[k] and x[col[k]]
    movsd   (%r8,%rax,8), %xmm1  # val[k]
    mulsd   (%r9,%r11,8), %xmm1  # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0         # sum += val[k] * x[col[k]]
    incq    %rax                 # k++
    cmpq    %rsi, %rax
    jl      .inner_loop

.Lstore:
    movsd   %xmm0, (%r10)        # y[i] = sum
    addq    $8, %rdx             # advance rowptr pointer
    addq    $8, %r10             # advance y pointer
    decq    %rdi                 # decrement row count
    jmp     row_loop

.Ldone:
    ret
