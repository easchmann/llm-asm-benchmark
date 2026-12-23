    .text
    .globl sort8
    .type sort8, @function

    .macro CE i, j
    cmpq    \j, \i
    movq    \i, %r12
    cmovg   \j, \i
    cmovg   %r12, \j
    .endm

sort8:
    pushq   %rbx
    pushq   %r12

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rax
    shrq    $3, %rax
    jz      .Ldone
    shlq    $6, %rax
    leaq    (%rsi,%rax), %rdi

.Lblock:
    movq    0(%rsi), %rax
    movq    8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    CE      %rax, %rdx
    CE      %rcx, %r8
    CE      %r9, %r11
    CE      %r10, %rbx

    CE      %rax, %r9
    CE      %rcx, %r10
    CE      %rdx, %r11
    CE      %r8, %rbx

    CE      %rax, %rcx
    CE      %rdx, %r8
    CE      %r9, %r10
    CE      %r11, %rbx

    CE      %rdx, %r9
    CE      %r8, %r10

    CE      %rcx, %r9
    CE      %r8, %r11

    CE      %rcx, %rdx
    CE      %r8, %r9
    CE      %r10, %r11

    movq    %rax, 0(%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8, 24(%rsi)
    movq    %r9, 32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jne     .Lblock

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
