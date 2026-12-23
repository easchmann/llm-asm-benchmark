    /* Compare-exchange: sort the two signed 64-bit registers ascending. */
    .macro  CE lo, hi
    movq    \lo, %r12
    cmpq    \hi, \lo
    cmovg   \hi, \lo
    cmovg   %r12, \hi
    .endm

    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 4
sort8:
    pushq   %rbx
    pushq   %r12

    /* rsi = current group, rdi = one-past-the-end of the array. */
    leaq    (%rsi,%rdi,8), %rdi

    .p2align 4
.Lsort8_group:
    movq     0(%rsi), %rax
    movq     8(%rsi), %rbx
    movq    16(%rsi), %rcx
    movq    24(%rsi), %rdx
    movq    32(%rsi), %r8
    movq    40(%rsi), %r9
    movq    48(%rsi), %r10
    movq    56(%rsi), %r11

    /* Optimal 19-comparator sorting network for eight elements. */
    CE      %rax, %rbx
    CE      %rcx, %rdx
    CE      %r8,  %r9
    CE      %r10, %r11

    CE      %rax, %rcx
    CE      %rbx, %rdx
    CE      %r8,  %r10
    CE      %r9,  %r11

    CE      %rbx, %rcx
    CE      %r9,  %r10
    CE      %rax, %r8
    CE      %rdx, %r11

    CE      %rbx, %r9
    CE      %rcx, %r10

    CE      %rbx, %r8
    CE      %rdx, %r10

    CE      %rcx, %r8
    CE      %rdx, %r9

    CE      %rdx, %r8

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
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
