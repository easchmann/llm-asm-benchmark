.globl spmv
.text

spmv:
    # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x
    # 7th arg y is at 8(%rsp)
    movq 8(%rsp), %r10       # r10 = y

    # rdi = number of rows remaining
    # rdx = current row pointer (rowptr[i])
    # r10 = current y position

.row_loop:
    test %rdi, %rdi
    jz .done

    # load k = rowptr[i] and end = rowptr[i+1]
    movq (%rdx), %rax        # k = rowptr[i]
    movq 8(%rdx), %rsi       # end = rowptr[i+1]

    xorpd %xmm0, %xmm0       # sum = 0.0

    # inner loop
.inner_loop:
    cmpq %rsi, %rax
    jge .store_row

    # col index
    movq (%rcx,%rax,8), %r11 # r11 = col[k]
    # val[k]
    movsd (%r8,%rax,8), %xmm1 # xmm1 = val[k]
    # x[col[k]]
    mulsd (%r9,%r11,8), %xmm1 # xmm1 *= x[col[k]]
    addsd %xmm1, %xmm0       # sum += xmm1

    incq %rax
    jmp .inner_loop

.store_row:
    movsd %xmm0, (%r10)      # y[i] = sum
    addq $8, %rdx            # rowptr pointer advances
    addq $8, %r10            # y pointer advances
    decq %rdi
    jmp .row_loop

.done:
    ret
