    .text
    .globl sort8
    .type sort8, @function

    # Order two signed 64-bit registers: \x = min(\x,\y), \y = max(\x,\y).
    # %r12 is used to preserve the original value of \x.
    .macro ORDER x, y
    movq    \x, %r12
    cmpq    \y, \x
    cmovg   \y, \x
    cmovg   %r12, \y
    .endm

sort8:
    pushq   %rbx
    pushq   %r12

    # %rsi = current group, %rdi = one past the final element.
    leaq    (%rsi,%rdi,8), %rdi

    .p2align 4
.Lsort8_group:
    movq     0(%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    # Optimal 19-comparator sorting network for eight inputs.
    ORDER   %rax, %rdx
    ORDER   %rcx, %r8
    ORDER   %r9,  %r11
    ORDER   %r10, %rbx

    ORDER   %rax, %r9
    ORDER   %rcx, %r10
    ORDER   %rdx, %r11
    ORDER   %r8,  %rbx

    ORDER   %rax, %rcx
    ORDER   %rdx, %r8
    ORDER   %r9,  %r10
    ORDER   %r11, %rbx

    ORDER   %rdx, %r9
    ORDER   %r8,  %r10

    ORDER   %rcx, %r9
    ORDER   %r8,  %r11

    ORDER   %rcx, %rdx
    ORDER   %r8,  %r9
    ORDER   %r10, %r11

    movq    %rax,   0(%rsi)
    movq    %rcx,   8(%rsi)
    movq    %rdx,  16(%rsi)
    movq    %r8,   24(%rsi)
    movq    %r9,   32(%rsi)
    movq    %r10,  40(%rsi)
    movq    %r11,  48(%rsi)
    movq    %rbx,  56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jne     .Lsort8_group

    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
