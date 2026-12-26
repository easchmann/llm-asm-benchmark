.globl prefix_sum

prefix_sum:
    xor %r8, %r8                # s = 0 (cumulative sum)
    xor %r9, %r9                # i = 0 (loop counter)
    
.loop:
    addq (%rsi,%r9,8), %r8      # s += a[i]
    movq %r8, (%rdx,%r9,8)      # out[i] = s
    incq %r9                     # i++
    cmpq %rdi, %r9               # compare i with n
    jl .loop                     # if i < n, continue loop
    
    ret
