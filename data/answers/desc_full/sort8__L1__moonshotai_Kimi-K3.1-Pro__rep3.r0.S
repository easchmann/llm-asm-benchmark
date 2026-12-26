    .text
    .globl sort8
    .type sort8, @function

    /* Signed compare-exchange: leave min in \x and max in \y. */
    .macro CE x, y
    movq    \x, %r12
    cmpq    \y, \x
    cmovgq  \y, \x
    cmovgq  %r12, \y
    .endm

sort8:
    pushq   %rbx
    pushq   %r12

    /* rdi = one-past-the-end address; rsi = current group address. */
    leaq    (%rsi,%rdi,8), %rdi

.Lsort8_group:
    movq     0(%rsi), %rax
    movq     8(%rsi), %rbx
    movq    16(%rsi), %rcx
    movq    24(%rsi), %rdx
    movq    32(%rsi), %r8
    movq    40(%rsi), %r9
    movq    48(%rsi), %r10
    movq    56(%rsi), %r11

    /* 19-comparator sorting network for eight elements. */
    CE      %rax, %rcx
    CE      %rbx, %rdx
    CE      %r8,  %r10
    CE      %r9,  %r11

    CE      %rax, %r8
    CE      %rbx, %r9
    CE      %rcx, %r10
    CE      %rdx, %r11

    CE      %rax, %rbx
    CE      %rcx, %rdx
    CE      %r8,  %r9
    CE      %r10, %r11

    CE      %rcx, %r8
    CE      %rdx, %r9

    CE      %rbx, %r8
    CE      %rdx, %r10

    CE      %rbx, %rcx
    CE      %rdx, %r8
    CE      %r9,  %r10

    movq    %rax,   0(%rsi)
    movq    %rbx,   8(%rsi)
    movq    %rcx,  16(%rsi)
    movq    %rdx,  24(%rsi)
    movq    %r8,   32(%rsi)
    movq    %r9,   40(%rsi)
    movq    %r10,  48(%rsi)
    movq    %r11,  56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jb      .Lsort8_group

    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
    .purgem CE

    .section .note.GNU-stack,"",@progbits
