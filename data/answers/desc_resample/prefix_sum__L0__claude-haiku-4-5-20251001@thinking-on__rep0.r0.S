.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorq %rax, %rax        # s = 0
    xorq %rcx, %rcx        # i = 0
    
.loop:
    addq (%rsi,%rcx,8), %rax    # s += a[i]
    movq %rax, (%rdx,%rcx,8)    # out[i] = s
    
    incq %rcx              # i++
    cmpq %rdi, %rcx        # if i < n, continue
    jl .loop
    
    ret
