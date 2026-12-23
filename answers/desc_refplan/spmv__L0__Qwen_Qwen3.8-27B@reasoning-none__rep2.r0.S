    .text
    .globl spmv
    .type spmv, @function
spmv:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # 8(%rsp) = y

    # Load y pointer into r10
    movq 8(%rsp), %r10

    # rdi = nrows (row counter)
    # rdx = rowptr (points to current row's start)
    # r10 = y (points to current row's output)

    .Lrow_loop:
    cmpq $0, %rdi
    jle .Ldone

    # Load rowptr[i] into rax (k)
    movq (%rdx), %rax
    # Load rowptr[i+1] into rsi (end)
    movq 8(%rdx), %rsi

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0

    .Lcol_loop:
    cmpq %rsi, %rax
    jge .Lcol_done

    # r11 = col[k] = col + 8*k
    movq (%rcx,%rax,8), %r11

    # val[k] = val + 8*k
    movsd (%r8,%rax,8), %xmm1

    # x[col[k]] = x + 8*col[k]
    movsd (%r9,%r11,8), %xmm2
    mulsd %xmm2, %xmm1

    # sum += val[k] * x[col[k]]
    addsd %xmm1, %xmm0

    # k++
    incq %rax
    jmp .Lcol_loop

    .Lcol_done:
    # Store sum to y[i]
    movsd %xmm0, (%r10)

    # Advance to next row
    addq $8, %rdx    # rowptr[i+1]
    addq $8, %r10    # y[i+1]
    decq %rdi        # remaining rows

    jmp .Lrow_loop

    .Ldone:
    ret
