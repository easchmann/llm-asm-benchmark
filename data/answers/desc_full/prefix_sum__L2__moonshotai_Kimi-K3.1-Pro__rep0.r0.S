    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum = 0

.Lprefix_sum_loop:
    addq    (%rsi), %rax            # sum += a[i]
    movq    %rax, (%rdx)            # out[i] = sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lprefix_sum_loop

    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
