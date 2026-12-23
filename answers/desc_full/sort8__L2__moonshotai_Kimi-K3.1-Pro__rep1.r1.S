    .text

    /* Compare-exchange: \x = min(\x,\y), \y = max(\x,\y), signed. */
    .macro CE x, y
    movq    \x, %rax
    cmpq    \y, \x
    cmovg   \y, \x
    cmovg   %rax, \y
    .endm

    .p2align 4
    .globl sort8
    .type sort8, @function
sort8:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = one-past-the-end pointer; rsi = current group. */
    leaq    (%rsi,%rdi,8), %rdi

    .p2align 4
.Lgroup:
    movq     0(%rsi), %r8
    movq     8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    /* Optimal 8-element sorting network: 19 compare-exchanges. */
    CE      %r8,  %r10
    CE      %r9,  %r11
    CE      %r12, %r14
    CE      %r13, %r15

    CE      %r8,  %r12
    CE      %r9,  %r13
    CE      %r10, %r14
    CE      %r11, %r15

    CE      %r8,  %r9
    CE      %r10, %r11
    CE      %r12, %r13
    CE      %r14, %r15

    CE      %r10, %r12
    CE      %r11, %r13

    CE      %r9,  %r12
    CE      %r11, %r14

    CE      %r9,  %r10
    CE      %r11, %r12
    CE      %r13, %r14

    movq    %r8,   0(%rsi)
    movq    %r9,   8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jne     .Lgroup

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
