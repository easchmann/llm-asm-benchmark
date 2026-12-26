.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array)
    # rdx = out (output array)
    
    xorq %rax, %rax        # rax = sum accumulator (initially 0)
    xorq %rcx, %rcx        # rcx = loop counter i (initially 0)
    
.loop:
    movq (%rsi,%rcx,8), %r8  # r8 = a[i]
    addq %r8, %rax           # sum += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = sum
    
    incq %rcx              # i++
    cmpq %rdi, %rcx        # compare i with n
    jl .loop               # if i < n, continue loop
    
    ret
