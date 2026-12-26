.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorq %rax, %rax     # s = 0
    xorq %rcx, %rcx     # i = 0

.Lloop:
    addq (%rsi, %rcx, 8), %rax   # s += a[i]
    movq %rax, (%rdx, %rcx, 8)   # out[i] = s
    incq %rcx            # i++
    cmpq %rcx, %rdi      # compare i with n
    jg .Lloop            # loop while i < n

    ret

.size prefix_sum, .-prefix_sum
