    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (System V ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y

    movq 8(%rsp), %r10       # r10 = y pointer

row_loop:
    testq %rdi, %rdi
    jle   done

    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx), %rax        # rax = k = rowptr[i]
    movq 8(%rdx), %rsi       # rsi = end = rowptr[i+1]

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0

inner_loop:
    cmpq %rsi, %rax
    jge   store_y

    # Load col[k]
    movq 8(%rcx,%rax,8), %r11    # r11 = col[k]

    # Load val[k]
    movsd 8(%r8,%rax,8), %xmm1   # xmm1 = val[k]

    # Load x[col[k]]
    movsd 8(%r9,%r11,8), %xmm2   # xmm2 = x[col[k]]

    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Increment k
    incq %rax
    jmp inner_loop

store_y:
    # Store y[i] = sum
    movsd %xmm0, (%r10)

    # Advance pointers
    addq $8, %rdx       # rowptr += 8 (one long)
    addq $8, %r10      # y += 8 (one double)

    # Decrement row counter
    decq %rdi
    jmp row_loop

done:
    ret

    .size spmv, .-spmv
