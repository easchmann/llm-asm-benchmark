    .text
    .globl gesummv
gesummv:
    # prologue: preserve callee-saved rbx
    pushq %rbx

    # copy runtime arguments
    movq %rdi, %r10            # r10 = n
    movsd %xmm0, %xmm2         # xmm2 = alpha
    movsd %xmm1, %xmm3         # xmm3 = beta

    # y (8th arg) is on stack, now at 16(%rsp) after push
    movq 16(%rsp), %r11        # r11 = y

    xorl %ebx, %ebx            # i = 0

outer_loop:
    cmpq %r10, %rbx
    jge done_outer

    # row offset = i * n
    movq %rbx, %rsi
    imulq %r10, %rsi

    # zero accumulators for tmp[i] and y[i]
    xorpd %xmm5, %xmm5         # sum_tmp
    xorpd %xmm6, %xmm6         # sum_y

    xorl %edi, %edi            # j = 0

inner_loop:
    cmpq %r10, %rdi
    jge inner_done

    # byte offset = (row_offset + j) * 8
    movq %rsi, %rax
    addq %rdi, %rax

    # load A[i*n+j], B[i*n+j], x[j]
    movsd (%rdx,%rax,8), %xmm0
    movsd (%rcx,%rax,8), %xmm1
    movsd (%r9,%rdi,8), %xmm4

    # tmp[i] += A[i*n+j] * x[j]
    mulsd %xmm4, %xmm0
    addsd %xmm0, %xmm5

    # y[i] += B[i*n+j] * x[j]
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm6

    incq %rdi
    jmp inner_loop

inner_done:
    # store tmp[i] (not required, but matches reference)
    movsd %xmm5, (%r8,%rbx,8)

    # y[i] = alpha * tmp[i] + beta * y[i]
    mulsd %xmm2, %xmm5         # alpha * tmp[i]
    mulsd %xmm3, %xmm6         # beta * y[i]
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r11,%rbx,8) # store y[i]

    incq %rbx
    jmp outer_loop

done_outer:
    popq %rbx
    ret
