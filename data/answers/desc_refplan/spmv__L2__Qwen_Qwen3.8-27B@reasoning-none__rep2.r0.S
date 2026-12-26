    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V calling convention:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # stack[0] (8(%rsp)) = y

    movq  8(%rsp), %r10      # r10 = y pointer

    # rdi = nrows (counter)
    # rdx = rowptr (will advance)
    # r10 = y (will advance)

    # We'll use:
    # rdi = remaining rows counter
    # rdx = pointer into rowptr (points to rowptr[i])
    # r10 = pointer into y (points to y[i])
    # rax = k (current nonzero index)
    # rsi_temp = end (rowptr[i+1]) - but rsi holds ncols, so we need another register
    # r11 = col[k]

    # Since we need to keep rsi for ncols (though we don't actually use ncols in the algorithm),
    # let's just use it. Actually ncols isn't used in the computation directly.
    # Let me re-plan: we don't need ncols at all!
    # 
    # Registers:
    # rdi = nrows (decrements)
    # rdx = rowptr pointer (advances by 8 each row)
    # r10 = y pointer (advances by 8 each row)
    # rcx = col (constant)
    # r8  = val (constant)
    # r9  = x (constant)
    # rax = k
    # rsi = end (rowptr[i+1]) - we can repurpose rsi since ncols isn't needed
    # r11 = col[k]

    # rsi will be reused to hold the end index

1:
    # For row i:
    # k = rowptr[i] = *(rdx)
    # end = rowptr[i+1] = *(rdx + 8)
    movq  0(%rdx), %rax      # rax = k = rowptr[i]
    movq  8(%rdx), %rsi      # rsi = end = rowptr[i+1]

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # Inner loop: while k < end
2:
    cmpq  %rsi, %rax
    jge   3f                  # if k >= end, exit inner loop

    # r11 = col[k] = *(rcx + 8*k)
    movq  (%rcx, %rax, 8), %r11

    # sum += val[k] * x[col[k]]
    # val[k] = *(r8 + 8*k)
    # x[col[k]] = *(r9 + 8*r11)
    movsd (%r8, %rax, 8), %xmm1    # xmm1 = val[k]
    mulsd (%r9, %r11, 8), %xmm1    # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0              # xmm0 += val[k] * x[col[k]]

    incq  %rax
    jmp   2b

3:
    # store sum to y[i]
    movsd %xmm0, 0(%r10)

    # advance pointers
    addq  $8, %rdx           # next rowptr entry
    addq  $8, %r10           # next y entry
    decq  %rdi
    jg    1b

    ret
