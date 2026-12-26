.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    movq %rdi, %rcx        # rcx = n
    xorl %eax, %eax        # s = 0

.Lloop:
    testq %rcx, %rcx
    jz .Ldone
    addq (%rsi), %rax      # s += a[i]
    movq %rax, (%rdx)      # out[i] = s
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jmp .Lloop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
