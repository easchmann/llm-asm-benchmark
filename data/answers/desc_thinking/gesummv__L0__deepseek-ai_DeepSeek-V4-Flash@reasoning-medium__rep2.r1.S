    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # preserve callee-saved rbx
    pushq %rbx

    # save runtime arguments
    movq %rdi, %r10            # r10 = n
    movsd %xmm0, %xmm2         # xmm2 = alpha
    movsd %xmm1, %xmm3         # xmm3 = beta
    movq 16(%rsp), %r11        # r11 = y (8th arg, after push)

    xorl %ebx, %ebx            # i = 0

.Louter:
    cmpq %r10, %rbx
    jge .Ldone

    # row offset = i * n
    movq %rbx, %rsi
    imulq %r10, %rsi

    # zero accumulators for tmp[i] and y[i]
    xorpd %xmm5, %xmm5         # tmp accumulator
    xorpd %xmm6, %xmm6         # y accumulator

    xorl %edi, %edi            # j = 0

.Linner:
    cmpq %r10, %rdi
    jge .Linner_done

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
    jmp .Linner

.Linner_done:
    # y[i] = alpha * tmp[i] + beta * y[i]
    mulsd %xmm2, %xmm5         # alpha * tmp
    mulsd %xmm3, %xmm6         # beta * y
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r11,%rbx,8) # store y[i]

    incq %rbx
    jmp .Louter

.Ldone:
    popq %rbx
    ret
