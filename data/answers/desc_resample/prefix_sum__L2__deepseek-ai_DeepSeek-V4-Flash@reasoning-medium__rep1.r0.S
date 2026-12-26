    .text
    .globl prefix_sum
prefix_sum:
    xor %eax, %eax           # sum = 0
    test %rdi, %rdi
    jle .Ldone               # if n <= 0, return (n is at least 1 anyway)
.Lloop:
    add (%rsi), %rax         # sum += *a
    mov %rax, (%rdx)         # *out = sum
    add $8, %rsi             # advance a pointer
    add $8, %rdx             # advance out pointer
    dec %rdi                 # n--
    jnz .Lloop
.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
