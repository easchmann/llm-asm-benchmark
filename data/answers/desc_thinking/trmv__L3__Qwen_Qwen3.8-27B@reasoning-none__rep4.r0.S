    .section .text
    .globl trmv
    .type trmv, @function
    .p2align 4

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # L
    movq    %rdx, %r14          # x
    movq    %rcx, %r15          # y

    xorq    %r10, %r10          # i = 0

.L_outer_loop:
    cmpq    %r12, %r10
    jge     .L_exit

    # rbx = i * n
    movq    %r12, %rbx
    imulq   %r10, %rbx

    # row_base = L + i*n
    leaq    (%r13, %rbx, 1), %rbx

    # Accumulate in xmm0
    xorps   %xmm0, %xmm0

    xorq    %r11, %r11          # j = 0

.L_inner_loop:
    cmpq    %r10, %r11
    jg      .L_store_row

    movsd   (%rbx, %r11, 8), %xmm1
    movsd   (%r14, %r11, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r11
    jmp     .L_inner_loop

.L_store_row:
    movsd   %xmm0, (%r15, %r10, 8)

    incq    %r10
    jmp     .L_outer_loop

.L_exit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
