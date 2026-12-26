.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    xorq %rax, %rax          # running sum = 0
    xorq %rcx, %rcx          # i = 0
    testq %rdi, %rdi         # n >= 1 per spec, but guard anyway
    jle .Lend
.Lloop:
    addq (%rsi, %rcx, 8), %rax   # rax += a[i]
    movq %rax, (%rdx, %rcx, 8)   # out[i] = rax
    incq %rcx
    cmpq %rcx, %rdi
    jne .Lloop
.Lend:
    ret
.size prefix_sum, .-prefix_sum
