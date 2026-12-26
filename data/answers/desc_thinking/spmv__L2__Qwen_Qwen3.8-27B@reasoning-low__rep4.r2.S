    .globl spmv
    .type spmv, @function
    .text

spmv:
    movq    8(%rsp), %r12          # r12 = y
    pushq   %r12

    testq   %rdi, %rdi
    jle     .Ldone

.Lrow_loop:
    movq    (%rdx), %r10           # r10 = rowptr[i]
    movq    8(%rdx), %r11          # r11 = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator = 0.0

.Linner:
    cmpq    %r10, %r11
    jge     .Linner_done
    movq    (%rcx,%r10,8), %r14    # r14 = col[r10]
    vmovsd  (%r9,%r14,8), %xmm1    # xmm1 = x[col[r10]]
    vmulsd  (%r8,%r10,8), %xmm1    # xmm1 = val[r10] * x[col[r10]]
    vaddsd  %xmm1, %xmm0           # xmm0 += xmm1
    incq    %r10
    jmp     .Linner

.Linner_done:
    vmovsd  %xmm0, (%r12)          # y[i] = accumulator
    addq    $8, %rdx               # rowptr += 1
    addq    $8, %r12               # y += 1
    decq    %rdi                   # nrows -= 1
    jnz     .Lrow_loop

.Ldone:
    popq    %r12
    ret

    .size spmv, .-spmv
