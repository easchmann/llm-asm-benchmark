    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    push    %rbx

    xorq    %rax, %rax          # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Louter:
    cmpq    %rdi, %rax
    jge     .Ldone

    pxor    %xmm2, %xmm2        # tmp_i = 0.0
    pxor    %xmm3, %xmm3        # y_i   = 0.0

    movq    %rax, %r10
    imulq   %rdi, %r10          # r10 = i*n

    xorq    %rbx, %rbx          # j = 0

.Linner:
    cmpq    %rdi, %rbx
    jge     .Linner_done

    leaq    (%r10,%rbx), %r11   # r11 = i*n + j

    movsd   (%rsi,%r11,8), %xmm4   # A[i*n+j]
    movsd   (%r8,%rbx,8), %xmm5    # x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%rdx,%r11,8), %xmm6   # B[i*n+j]
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3

    incq    %rbx
    jmp     .Linner

.Linner_done:
    movsd   %xmm2, (%rcx,%rax,8)   # tmp[i] (scratch, optional store)

    movsd   %xmm0, %xmm7
    mulsd   %xmm2, %xmm7            # alpha * tmp_i
    movsd   %xmm1, %xmm8
    mulsd   %xmm3, %xmm8            # beta * y_i
    addsd   %xmm8, %xmm7

    movsd   %xmm7, (%r9,%rax,8)     # y[i]

    incq    %rax
    jmp     .Louter

.Ldone:
    pop     %rbx
    ret

    .size gesummv, .-gesummv
