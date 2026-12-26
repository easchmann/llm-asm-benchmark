.text
.globl prefix_sum

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorq %rax, %rax        # sum = 0
    xorq %rcx, %rcx        # i = 0
    
.loop:
    addq (%rsi,%rcx,8), %rax # sum += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = sum
    incq %rcx              # i++
    cmpq %rcx, %rdi        # compare i with n
    jg .loop               # if i < n, continue
    
    ret
