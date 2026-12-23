.globl spmv
spmv:
    # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x
    # y is on the stack at 8(%rsp)
    movq    8(%rsp), %r10        # r10 = y

    # rdi is the row loop counter (nrows)
    # rdx points to rowptr[i]; at start i=0

Row_loop:
    testq   %rdi, %rdi
    jz      done

    # k = rowptr[i]; end = rowptr[i+1]
    movq    (%rdx), %rax         # k = rowptr[i]
    movq    8(%rdx), %rsi        # end = rowptr[i+1]

    xorpd   %xmm0, %xmm0         # sum = 0.0

Inner_loop:
    cmpq    %rsi, %rax
    jge     store_sum

    # r11 = col[k]
    movq    (%rcx,%rax,8), %r11
    # load val[k]
    movsd   (%r8,%rax,8), %xmm1
    # multiply by x[col[k]]
    mulsd   (%r9,%r11,8), %xmm1
    # add to sum
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     Inner_loop

store_sum:
    # y[i] = sum
    movsd   %xmm0, (%r10)

    # advance to next row
    addq    $8, %rdx             # rowptr++
    addq    $8, %r10             # y++
    decq    %rdi                 # --nrows
    jmp     Row_loop

done:
    ret
