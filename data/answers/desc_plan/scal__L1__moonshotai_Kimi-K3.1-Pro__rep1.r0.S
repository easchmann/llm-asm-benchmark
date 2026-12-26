    .text
    .globl  scal
    .type   scal, @function
scal:
    # r8 = n rounded down to a multiple of four
    movq    %rdi, %r8
    andq    $-4, %r8

    # rax = element index i
    xorl    %eax, %eax

    # ymm1 = { a, a, a, a }; xmm0 retains a for the scalar tail
    vbroadcastsd %xmm0, %ymm1

.Lscal_vector_loop:
    cmpq    %r8, %rax
    jae     .Lscal_tail_loop

    vmovupd (%rsi, %rax, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %rax, 8)

    addq    $4, %rax
    jmp     .Lscal_vector_loop

.Lscal_tail_loop:
    cmpq    %rdi, %rax
    jae     .Lscal_done

    vmovsd  (%rsi, %rax, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi, %rax, 8)

    incq    %rax
    jmp     .Lscal_tail_loop

.Lscal_done:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
