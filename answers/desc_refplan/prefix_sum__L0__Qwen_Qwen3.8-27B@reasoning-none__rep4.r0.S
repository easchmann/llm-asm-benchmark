    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorl %ecx, %ecx      # i = 0
    xorl %eax, %eax      # s = 0

.loop:
    movq (%rsi), %r8     # r8 = a[i]
    addq %r8, %rax       # s += a[i]
    movq %rax, (%rdx)    # out[i] = s

    addq $8, %rsi        # a += 8
    addq $8, %rdx        # out += 8
    addq $1, %rcx        # i += 1
    cmpq %rcx, %rdi      # compare i with n
    jl .loop             # if i < n, loop

    ret

    .size prefix_sum, .-prefix_sum
