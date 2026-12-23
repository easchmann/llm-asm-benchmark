    .text
    .globl sort8
    .type sort8, @function

    .macro compare_exchange p, q
    movq    \p, %rbp
    cmpq    \q, \p
    cmovg   \q, \p
    cmovg   %rbp, \q
    .endm

sort8:
    pushq   %rbx
    pushq   %rbp

    shrq    $3, %rdi

.Lgroup:
    movq     0(%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    compare_exchange %rax, %rcx
    compare_exchange %rdx, %r8
    compare_exchange %r9,  %r10
    compare_exchange %r11, %rbx
    compare_exchange %rax, %rdx
    compare_exchange %rcx, %r8
    compare_exchange %r9,  %r11
    compare_exchange %r10, %rbx
    compare_exchange %rcx, %rdx
    compare_exchange %r10, %r11
    compare_exchange %rax, %r9
    compare_exchange %r8,  %rbx
    compare_exchange %rcx, %r10
    compare_exchange %rdx, %r11
    compare_exchange %rcx, %r9
    compare_exchange %r8,  %r11
    compare_exchange %rdx, %r9
    compare_exchange %r8,  %r10
    compare_exchange %r8,  %r9

    movq    %rax,  0(%rsi)
    movq    %rcx,  8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jne     .Lgroup

    popq    %rbp
    popq    %rbx
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
