    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    # Arguments:
    #   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
    #   r8  = val,   r9  = x,     8(%rsp) = y
    movq    8(%rsp), %r10           # r10 = y (7th argument, passed on stack)
    testq   %rdi, %rdi
    jle     .Ldone                  # no rows -> nothing to do
.Lrow_loop:
    movq    (%rdx), %rax            # rax = k   = rowptr[i]
    movq    8(%rdx), %rsi           # rsi = end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0
    cmpq    %rsi, %rax
    jge     .Lrow_done              # empty row: store 0.0
.Linner_loop:
    movq    (%rcx,%rax,8), %r11     # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1  # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += val[k] * x[col[k]]
    incq    %rax                    # k++
    cmpq    %rsi, %rax
    jl      .Linner_loop            # while k < end
.Lrow_done:
    vmovsd  %xmm0, (%r10)           # y[i] = sum
    addq    $8, %rdx                # advance rowptr pointer
    addq    $8, %r10                # advance y pointer
    decq    %rdi
    jnz     .Lrow_loop              # while rows remain
.Ldone:
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
