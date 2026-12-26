    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # n >= 1, so the first element is always present.
    movq    (%rsi), %rax
    movq    %rax, (%rdx)

    decq    %rdi
    je      .Ldone

    addq    $8, %rsi
    addq    $8, %rdx

    .p2align 4
.Lloop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
