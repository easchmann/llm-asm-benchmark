    .text
    .p2align 4
    .globl sort8
    .type sort8, @function

    # Compare-exchange two registers, leaving min in \lo and max in \hi.
    .macro COMPARE_SWAP lo, hi
    movq    \lo, %rbx
    cmpq    \hi, \lo
    cmovg   \hi, \lo
    cmovg   %rbx, \hi
    .endm

sort8:
    pushq   %rbx
    pushq   %rbp

    # %rsi = current group, %rbp = one-past-the-end pointer.
    leaq    (%rsi,%rdi,8), %rbp

.Lgroup:
    movq     0(%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %rdi
    movq    32(%rsi), %r8
    movq    40(%rsi), %r9
    movq    48(%rsi), %r10
    movq    56(%rsi), %r11

    # Eight-input sorting network: 19 compare-exchanges, depth 6.
    COMPARE_SWAP %rax, %rdx
    COMPARE_SWAP %rcx, %rdi
    COMPARE_SWAP %r8,  %r10
    COMPARE_SWAP %r9,  %r11

    COMPARE_SWAP %rax, %r8
    COMPARE_SWAP %rcx, %r9
    COMPARE_SWAP %rdx, %r10
    COMPARE_SWAP %rdi, %r11

    COMPARE_SWAP %rax, %rcx
    COMPARE_SWAP %rdx, %rdi
    COMPARE_SWAP %r8,  %r9
    COMPARE_SWAP %r10, %r11

    COMPARE_SWAP %rdx, %r8
    COMPARE_SWAP %rdi, %r9

    COMPARE_SWAP %rcx, %r8
    COMPARE_SWAP %rdi, %r10

    COMPARE_SWAP %rcx, %rdx
    COMPARE_SWAP %rdi, %r8
    COMPARE_SWAP %r9,  %r10

    movq    %rax,  0(%rsi)
    movq    %rcx,  8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %rdi, 24(%rsi)
    movq    %r8,  32(%rsi)
    movq    %r9,  40(%rsi)
    movq    %r10, 48(%rsi)
    movq    %r11, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rbp, %rsi
    jne     .Lgroup

    popq    %rbp
    popq    %rbx
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
