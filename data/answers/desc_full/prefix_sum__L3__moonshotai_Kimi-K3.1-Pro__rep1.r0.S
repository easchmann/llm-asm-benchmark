.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum = 0

.Lprefix_sum_loop:
    addq    (%rsi), %rax            # sum += *a
    movq    %rax, (%rdx)            # *out = sum
    addq    $8, %rsi                # advance input pointer
    addq    $8, %rdx                # advance output pointer
    decq    %rdi
    jne     .Lprefix_sum_loop

    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
