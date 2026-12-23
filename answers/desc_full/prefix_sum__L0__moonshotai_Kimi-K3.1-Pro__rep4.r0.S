    .text
    .p2align 4
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              /* running sum */

    movq    %rdi, %rcx
    shrq    $2, %rcx                /* number of four-element blocks */
    jz      .Ltail

    .p2align 4
.Lblock_loop:
    addq    0(%rsi), %rax
    movq    %rax, 0(%rdx)
    addq    8(%rsi), %rax
    movq    %rax, 8(%rdx)
    addq    16(%rsi), %rax
    movq    %rax, 16(%rdx)
    addq    24(%rsi), %rax
    movq    %rax, 24(%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lblock_loop

.Ltail:
    andl    $3, %edi                /* remaining element count */
    jz      .Ldone

.Ltail_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
