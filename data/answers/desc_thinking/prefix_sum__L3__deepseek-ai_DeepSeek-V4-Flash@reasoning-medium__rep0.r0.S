    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl %eax, %eax          # sum = 0
    testq %rdi, %rdi         # if n == 0, return
    jz .Lend
.Lloop:
    addq (%rsi), %rax        # sum += a[i]
    movq %rax, (%rdx)        # out[i] = sum
    decq %rdi                # n--
    jz .Lend
    addq $8, %rsi            # a++
    addq $8, %rdx            # out++
    jmp .Lloop
.Lend:
    ret
    .size prefix_sum, .-prefix_sum
