    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Load y pointer (7th argument) from stack before pushing registers
    movq 8(%rsp), %r10

    # Save callee-saved registers that we will use
    pushq %rbx
    pushq %r12

    # Arguments:
    #   rdi = nrows
    #   rsi = ncols (not used)
    #   rdx = rowptr (long*)
    #   rcx = col    (long*)
    #   r8  = val    (double*)
    #   r9  = x      (double*)
    #   r10 = y      (double*)  (loaded from stack)
    #
    # We use:
    #   r11 = row index i
    #   rax = start / col_index temporary
    #   rbx = end   (callee-saved)
    #   r12 = k     (callee-saved)

    xorl %r11d, %r11d          # i = 0

.Lrow_loop:
    cmpq %rdi, %r11            # i < nrows ?
    jge .Ldone

    # start = rowptr[i]
    movq (%rdx,%r11,8), %rax
    # end = rowptr[i+1]
    movq 8(%rdx,%r11,8), %rbx

    cmpq %rbx, %rax
    jae .Lempty_row

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # k = start
    movq %rax, %r12

.Linner_loop:
    cmpq %rbx, %r12
    jge .Linner_done

    # col_index = col[k]
    movq (%rcx,%r12,8), %rax
    # x_val = x[col_index]
    movsd (%r9,%rax,8), %xmm1
    # val_val = val[k]
    movsd (%r8,%r12,8), %xmm2
    # xmm1 = val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    # sum += val[k] * x[col[k]]
    addsd %xmm1, %xmm0

    incq %r12
    jmp .Linner_loop

.Linner_done:
    # y[i] = sum
    movsd %xmm0, (%r10,%r11,8)
    jmp .Lnext_row

.Lempty_row:
    # y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%r11,8)

.Lnext_row:
    incq %r11
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    ret

    .size spmv, .-spmv
