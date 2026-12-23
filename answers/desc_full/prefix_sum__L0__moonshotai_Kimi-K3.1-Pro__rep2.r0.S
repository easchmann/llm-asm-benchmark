    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum

    cmpq    $4, %rdi
    jb      .Ltail

    # End of the four-element blocks.
    movq    %rdi, %rcx
    andq    $-4, %rcx
    leaq    (%rsi,%rcx,8), %r8

    .p2align 4
.Lloop4:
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
    cmpq    %r8, %rsi
    jne     .Lloop4

    andq    $3, %rdi
    je      .Ldone

    .p2align 4
.Ltail:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
