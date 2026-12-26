.globl spmv
spmv:
    movq    8(%rsp), %r10        # load y from stack
    xorq    %rdi, %rdi           # row index, not used explicitly in plan
    # We'll structure as:
    # rdx = rowptr, r10 = y, rcx = col, r8 = val, r9 = x
    # We need to iterate rows = nrows, and for each row iterate k.

    # We'll use:
    # rdi = nrows (loop counter)
    # rdx = current rowptr pointer
    # r10 = current y pointer

Row_loop:
    testq   %rdi, %rdi
    jz      done

    movq    (%rdx), %rax         # k = rowptr[i]
    movq    8(%rdx), %rsi        # end = rowptr[i+1]

    xorpd   %xmm0, %xmm0         # sum = 0.0

Inner_loop:
    cmpq    %rsi, %rax
    jge     store_sum

    movq    (%rcx,%rax,8), %r11  # col[k]
    movsd   (%r8,%rax,8), %xmm1  # val[k]
    mulsd   (%r9,%r11,8), %xmm1  # times x[col[k]]
    addsd   %xmm1, %xmm0         # sum += product

    incq    %rax
    jmp     Inner_loop

store_sum:
    movsd   %xmm0, (%r10)        # y[i] = sum
    addq    $8, %rdx             # rowptr++  (move to next i)
    addq    $8, %r10             # y++
    decq    %rdi
    jmp     Row_loop

done:
    ret
