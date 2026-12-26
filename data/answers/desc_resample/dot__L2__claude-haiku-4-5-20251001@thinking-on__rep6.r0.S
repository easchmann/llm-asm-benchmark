.text
.globl dot
.type dot, @function

dot:
    # rdi = n (number of elements)
    # rsi = x pointer
    # rdx = y pointer
    # returns in xmm0
    
    xorpd %xmm0, %xmm0      # accumulator = 0.0
    
    # Process pairs of elements (2 doubles = 16 bytes at a time)
    mov %rdi, %rax
    shr $1, %rax            # rax = n / 2
    test %rax, %rax
    jz .remainder
    
.loop:
    movupd (%rsi), %xmm1    # load x[i] and x[i+1]
    movupd (%rdx), %xmm2    # load y[i] and y[i+1]
    mulpd %xmm2, %xmm1      # multiply element-wise
    addpd %xmm1, %xmm0      # accumulate
    
    add $16, %rsi           # advance x pointer by 2 doubles
    add $16, %rdx           # advance y pointer by 2 doubles
    dec %rax
    jnz .loop
    
.remainder:
    # Handle remaining element if n is odd
    test $1, %rdi
    jz .sum
    
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
.sum:
    # Horizontal sum: xmm0[0] = xmm0[0] + xmm0[1]
    # xmm0 contains 2 doubles; extract high 64 bits to low 64 bits of xmm1
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0      # add lower halves, result in xmm0[0]
    
    ret

.size dot, .-dot
