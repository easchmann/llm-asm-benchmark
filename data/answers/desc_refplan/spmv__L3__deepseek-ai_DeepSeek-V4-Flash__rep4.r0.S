.globl spmv
spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # 8(%rsp) = y
    movq 8(%rsp), %r10          # r10 = y

    xorl %eax, %eax             # k = 0 (will be overwritten per row)
    
row_loop:
    testq %rdi, %rdi
    jz done                     # if nrows == 0, exit

    # load rowptr[i] and rowptr[i+1]
    movq (%rdx), %rax          # k = rowptr[i]
    movq 8(%rdx), %rsi         # end = rowptr[i+1]

    # sum = 0.0
    xorpd %xmm0, %xmm0

    cmpq %rsi, %rax
    jge store_row               # if k >= end, skip inner loop

inner_loop:
    # r11 = col[k]
    movq (%rcx,%rax,8), %r11
    # xmm1 = val[k] * x[col[k]]
    movsd (%r8,%rax,8), %xmm1
    mulsd (%r9,%r11,8), %xmm1
    # sum += xmm1
    addsd %xmm1, %xmm0

    incq %rax
    cmpq %rsi, %rax
    jl inner_loop

store_row:
    # y[i] = sum
    movsd %xmm0, (%r10)

    # advance pointers
    addq $8, %rdx               # rowptr++
    addq $8, %r10               # y++
    decq %rdi
    jmp row_loop

done:
    ret
