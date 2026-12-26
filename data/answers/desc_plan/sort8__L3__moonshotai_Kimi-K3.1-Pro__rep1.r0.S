    .macro SORT8_CE lo, hi
        movq    \lo, %rdi
        cmpq    \hi, \lo
        cmovgq  \hi, \lo
        cmovgq  %rdi, \hi
    .endm

    .text
    .p2align 4
    .globl sort8
    .type sort8, @function
sort8:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %rbx              # Current group base pointer.
    movq    %rdi, %r12              # Number of complete groups.
    shrq    $3, %r12
    testq   %r12, %r12
    je      .Lsort8_return

.Lsort8_loop:
    movq     0(%rbx), %r8           # x0
    movq     8(%rbx), %r9           # x1
    movq    16(%rbx), %r10          # x2
    movq    24(%rbx), %r11          # x3
    movq    32(%rbx), %rax          # x4
    movq    40(%rbx), %rcx          # x5
    movq    48(%rbx), %rdx          # x6
    movq    56(%rbx), %rsi          # x7

    # 19-comparator sorting network. Each comparator performs a
    # signed compare-exchange, putting the smaller value first.
    SORT8_CE %r8,  %r9              # (0,1)
    SORT8_CE %r10, %r11             # (2,3)
    SORT8_CE %rax, %rcx             # (4,5)
    SORT8_CE %rdx, %rsi             # (6,7)

    SORT8_CE %r8,  %r10             # (0,2)
    SORT8_CE %r9,  %r11             # (1,3)
    SORT8_CE %rax, %rdx             # (4,6)
    SORT8_CE %rcx, %rsi             # (5,7)

    SORT8_CE %r9,  %r10             # (1,2)
    SORT8_CE %rcx, %rdx             # (5,6)
    SORT8_CE %r8,  %rax             # (0,4)
    SORT8_CE %r11, %rsi             # (3,7)

    SORT8_CE %r9,  %rcx             # (1,5)
    SORT8_CE %r10, %rdx             # (2,6)

    SORT8_CE %r9,  %rax             # (1,4)
    SORT8_CE %r11, %rdx             # (3,6)

    SORT8_CE %r10, %rax             # (2,4)
    SORT8_CE %r11, %rcx             # (3,5)

    SORT8_CE %r11, %rax             # (3,4)

    movq    %r8,   0(%rbx)
    movq    %r9,   8(%rbx)
    movq    %r10, 16(%rbx)
    movq    %r11, 24(%rbx)
    movq    %rax, 32(%rbx)
    movq    %rcx, 40(%rbx)
    movq    %rdx, 48(%rbx)
    movq    %rsi, 56(%rbx)

    addq    $64, %rbx
    subq    $1, %r12
    jne     .Lsort8_loop

.Lsort8_return:
    popq    %r12
    popq    %rbx
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
