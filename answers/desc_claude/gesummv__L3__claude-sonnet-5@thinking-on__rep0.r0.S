    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    pushq   %r12
    pushq   %r13

    movq    %rdi, %r10        # r10 = n
    movsd   %xmm0, %xmm14     # xmm14 = alpha
    movsd   %xmm1, %xmm15     # xmm15 = beta

    xorq    %r11, %r11        # i = 0

.Louter:
    cmpq    %r10, %r11
    jge     .Lend

    movq    %r11, %rax
    imulq   %r10, %rax        # rax = i*n
    leaq    (%rsi,%rax,8), %r12   # r12 = &A[i*n]
    leaq    (%rdx,%rax,8), %r13   # r13 = &B[i*n]

    xorpd   %xmm2, %xmm2      # sum_a = 0
    xorpd   %xmm3, %xmm3      # sum_b = 0

    xorq    %rdi, %rdi        # j = 0

.Linner:
    cmpq    %r10, %rdi
    jge     .Linner_end

    movsd   (%r8,%rdi,8), %xmm4     # x[j]
    movsd   (%r12,%rdi,8), %xmm5    # A[i*n+j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2            # sum_a += A[i*n+j]*x[j]

    movsd   (%r13,%rdi,8), %xmm6    # B[i*n+j]
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3            # sum_b += B[i*n+j]*x[j]

    incq    %rdi
    jmp     .Linner

.Linner_end:
    movsd   %xmm2, (%rcx,%r11,8)    # tmp[i] = sum_a

    mulsd   %xmm14, %xmm2           # alpha*sum_a
    mulsd   %xmm15, %xmm3           # beta*sum_b
    addsd   %xmm3, %xmm2            # alpha*sum_a + beta*sum_b

    movsd   %xmm2, (%r9,%r11,8)     # y[i]

    incq    %r11
    jmp     .Louter

.Lend:
    popq    %r13
    popq    %r12
    ret

    .size gesummv, .-gesummv
