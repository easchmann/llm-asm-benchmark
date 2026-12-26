.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorl %eax, %eax                 # s = 0

.Lloop:
    addq (%rsi), %rax               # s += a[i]
    movq %rax, (%rdx)               # out[i] = s
    addq $8, %rsi                   # advance a
    addq $8, %rdx                   # advance out
    decq %rdi                       # n is at least 1
    jnz .Lloop

    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
