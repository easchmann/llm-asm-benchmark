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

    movq 8(%rsp), %r10       # r10 = y

row_loop:
    testq %rdi, %rdi
    jle   done

    # k = rowptr[i] (index)
    movq (%rdx), %rax        # rax = k = rowptr[i]
    # end = rowptr[i+1] (index)
    movq 8(%rdx), %rsi       # rsi = end = rowptr[i+1]

    # sum = 0.0
    xorpd %xmm0, %xmm0

inner_loop:
    cmpq %rsi, %rax
    jge   store_y

    # col_k = col[k]  where col is array of long (8 bytes each)
    leaq (%rcx,%rax,8), %r11   # r11 = &col[k]
    movq (%r11), %r11          # r11 = col[k] (index into x)

    # v = val[k]  where val is array of double (8 bytes each)
    leaq (%r8,%rax,8), %r12    # r12 = &val[k]
    movsd (%r12), %xmm1        # xmm1 = val[k]

    # xk = x[col_k]
    leaq (%r9,%r11,8), %r13    # r13 = &x[col_k]
    movsd (%r13), %xmm2        # xmm2 = x[col_k]

    # product = v * xk
    mulsd %xmm2, %xmm1

    # sum += product
    addsd %xmm1, %xmm0

    # k++
    incq %rax
    jmp inner_loop

store_y:
    # y[i] = sum
    movsd %xmm0, (%r10)

    # Advance rowptr pointer by 8 bytes (one long)
    addq $8, %rdx
    # Advance y pointer by 8 bytes (one double)
    addq $8, %r10

    decq %rdi
    jmp row_loop

done:
    ret

.size spmv, .-spmv
