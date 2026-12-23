.globl spmv
spmv:
    # rdi = nrows
    # rsi = ncols (unused)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y

    movq 8(%rsp), %r10        # r10 = y

    xorps %xmm0, %xmm0        # clear xmm0 (not strictly necessary per iteration due to reload)

.spmv_row_loop:
    testq %rdi, %rdi
    jz .spmv_done

    movq (%rdx), %rax         # k = rowptr[i]
    movq 8(%rdx), %rsi        # end = rowptr[i+1]

    xorpd %xmm0, %xmm0        # sum = 0.0

.spmv_inner_loop:
    cmpq %rsi, %rax
    jge .spmv_store

    movq (%rcx,%rax,8), %r11  # r11 = col[k]
    movsd (%r8,%rax,8), %xmm1 # xmm1 = val[k]
    mulsd (%r9,%r11,8), %xmm1 # xmm1 *= x[col[k]]
    addsd %xmm1, %xmm0        # sum += xmm1

    incq %rax
    jmp .spmv_inner_loop

.spmv_store:
    movsd %xmm0, (%r10)       # y[i] = sum
    addq $8, %rdx             # rowptr++ (advance to next row)
    addq $8, %r10             # y++
    decq %rdi
    jmp .spmv_row_loop

.spmv_done:
    ret
