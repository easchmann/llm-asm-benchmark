    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %r8, %r8            # s = 0
    xor %ecx, %ecx          # i = 0
.Lloop:
    movq (%rsi,%rcx,8), %r9 # load a[i]
    addq %r9, %r8           # s += a[i]
    movq %r8, (%rdx,%rcx,8) # out[i] = s
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lloop
    ret
    .size prefix_sum, .-prefix_sum
