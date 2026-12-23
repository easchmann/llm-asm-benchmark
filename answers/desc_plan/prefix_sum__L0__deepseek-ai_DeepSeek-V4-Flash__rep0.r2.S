.globl prefix_sum
.text

prefix_sum:
    xorl %eax, %eax
.Lloop:
    testq %rdi, %rdi
    jz .Ldone
    addq (%rsi), %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop
.Ldone:
    ret
