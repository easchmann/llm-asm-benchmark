.globl dot
dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # rdx = y (pointer to array of doubles)
    # Return value in xmm0 (double)
    
    xorpd %xmm0, %xmm0      # xmm0 = 0.0 (accumulator)
    xor %rax, %rax          # rax = 0 (loop index)
    
.loop:
    movsd (%rsi,%rax,8), %xmm1    # xmm1 = x[i]
    mulsd (%rdx,%rax,8), %xmm1    # xmm1 = x[i] * y[i]
    addsd %xmm1, %xmm0            # xmm0 += xmm1
    
    inc %rax                       # i++
    cmp %rax, %rdi                 # i < n?
    jg .loop                       # if yes, continue loop
    
    ret
