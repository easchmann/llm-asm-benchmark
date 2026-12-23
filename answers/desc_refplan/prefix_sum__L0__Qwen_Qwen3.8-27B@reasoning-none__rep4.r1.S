    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # Use r12 as loop counter to avoid 32-bit zero-extension issue
    # Actually, let's use a proper 64-bit approach
    
    movq %rdi, %r12     # r12 = n (save n)
    xorq %rax, %rax     # rax = 0 (running sum s)
    xorq %rcx, %rcx     # rcx = 0 (index i)

.loop:
    movq (%rsi,%rcx,8), %r8   # r8 = a[i]
    addq %r8, %rax            # s += a[i]
    movq %rax, (%rdx,%rcx,8)  # out[i] = s

    addq $1, %rcx             # i += 1
    cmpq %rcx, %r12           # compare i with n
    jl .loop                  # if i < n, loop

    ret

    .size prefix_sum, .-prefix_sum
