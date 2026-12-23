    .globl spmv
    .type spmv, @function
    .text

spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow_loop:
    movq    (%rdx), %r11           # r11 = rowptr[i] (current index)
    movq    8(%rdx), %rax          # rax = rowptr[i+1] (end index)
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator = 0.0

.Linner:
    cmpq    %rax, %r11
    jge     .Linner_done
    movq    (%rcx,%r11,8), %rsi    # rsi = col[r11]
    vmovsd  (%r9,%rsi,8), %xmm1    # xmm1 = x[col[r11]]
    vmulsd  (%r8,%r11,8), %xmm1, %xmm1  # xmm1 = val[r11] * xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0 = xmm1 + xmm0
    incq    %r11
    jmp     .Linner

.Linner_done:
    vmovsd  %xmm0, (%r10)          # y[i] = accumulator
    addq    $8, %rdx               # rowptr += 1
    addq    $8, %r10               # y += 1
    decq    %rdi                   # nrows -= 1
    jnz     .Lrow_loop

.Ldone:
    ret

    .size spmv, .-spmv
