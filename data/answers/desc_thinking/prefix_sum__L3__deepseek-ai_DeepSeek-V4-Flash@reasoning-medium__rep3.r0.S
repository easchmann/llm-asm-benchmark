    .text
    .globl prefix_sum
prefix_sum:
    xorl %eax, %eax          # sum = 0
    testq %rdi, %rdi         # if n <= 0, return
    jle .Ldone
.Lloop:
    addq (%rsi), %rax        # sum += *a
    movq %rax, (%rdx)        # *out = sum
    addq $8, %rsi            # a++
    addq $8, %rdx            # out++
    decq %rdi                # n--
    jne .Lloop
.Ldone:
    ret
