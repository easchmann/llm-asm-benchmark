    .file   "dot.S"
    .globl  dot
    .type   dot, @function

dot:
    # rdi = n
    # rsi = x
    # rdx = y
    # Return in xmm0

    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rsi, %r12      # r12 = x pointer
    mov     %rdx, %r13      # r13 = y pointer
    mov     %rdi, %r14      # r14 = n (count)

    # Initialize accumulator to zero
    xorpd   %xmm0, %xmm0

    # Scalar loop
.Lloop:
    test    %r14, %r14
    je      .Ldone

    movsd   (%r12), %xmm1
    movsd   (%r13), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %r12
    addq    $8, %r13
    dec     %r14

    jmp     .Lloop

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   dot, .-dot
