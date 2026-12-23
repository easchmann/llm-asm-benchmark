    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Arguments:
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi = A
    #   rdx = B
    #   rcx = tmp
    #   r8  = x
    #   r9  = y

    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13

    xorq    %r10, %r10        # i = 0

.Louter:
    cmpq    %rdi, %r10
    jge     .Lcleanup

    xorq    %r11, %r11        # j = 0
    xorpd   %xmm2, %xmm2      # sum_a = 0
    xorpd   %xmm3, %xmm3      # sum_b = 0

    movq    %r10, %rax
    imulq   %rdi, %rax        # rax = i*n

    leaq    (%rsi,%rax,8), %r12   # &A[i*n]
    leaq    (%rdx,%rax,8), %r13   # &B[i*n]

.Linner:
    cmpq    %rdi, %r11
    jge     .Linner_done

    movsd   (%r8,%r11,8), %xmm5      # x[j]

    movsd   (%r12,%r11,8), %xmm4     # A[i][j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2             # sum_a += A[i][j]*x[j]

    movsd   (%r13,%r11,8), %xmm6     # B[i][j]
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3             # sum_b += B[i][j]*x[j]

    incq    %r11
    jmp     .Linner

.Linner_done:
    movsd   %xmm2, (%rcx,%r10,8)     # tmp[i] = sum_a (scratch)

    mulsd   %xmm0, %xmm2              # alpha * sum_a
    mulsd   %xmm1, %xmm3              # beta * sum_b
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%r10,8)       # y[i] = alpha*sum_a + beta*sum_b

    incq    %r10
    jmp     .Louter

.Lcleanup:
    popq    %r13
    popq    %r12

.Ldone:
    ret

    .size gesummv, .-gesummv
