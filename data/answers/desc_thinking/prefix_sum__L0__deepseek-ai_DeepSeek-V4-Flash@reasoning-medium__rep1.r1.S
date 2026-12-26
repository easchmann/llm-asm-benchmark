    .text
    .globl prefix_sum
prefix_sum:
    xorq %rax, %rax                # s = 0

    testq %rdi, %rdi
    jz   .Ldone

.Lloop:
    movq (%rsi), %rcx              # a[i]
    addq %rcx, %rax                # s += a[i]
    movq %rax, (%rdx)              # out[i] = s

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz  .Lloop

.Ldone:
    ret
