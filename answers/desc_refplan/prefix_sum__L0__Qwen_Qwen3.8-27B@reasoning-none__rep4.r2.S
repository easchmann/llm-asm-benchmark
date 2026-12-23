    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # Use caller-saved registers only: rcx, rax, r8
    # n is at least 1

    xorq %rax, %rax     # rax = 0 (running sum s)
    xorq %rcx, %rcx     # rcx = 0 (index i)

.loop:
    movq (%rsi,%rcx,8), %r8   # r8 = a[i]
    addq %r8, %rax            # s += a[i]
    movq %rax, (%rdx,%rcx,8)  # out[i] = s

    addq $1, %rcx             # i += 1
    cmpq %rcx, %rdi           # compare i with n (rdi still holds n)
    jl .loop                  # if i < n, loop

    ret

    .size prefix_sum, .-prefix_sum
