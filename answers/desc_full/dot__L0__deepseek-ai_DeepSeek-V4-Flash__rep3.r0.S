.globl dot
.text

dot:
    # System V AMD64 calling convention:
    # rdi = n, rsi = x, rdx = y
    # Compute dot product of arrays x and y
    
    xorps %xmm0, %xmm0          # accumulator (scalar) = 0
    xor %eax, %eax               # loop counter i = 0
    
    # Use scalar loop for simplicity and correctness
    # (Could be vectorized, but this is straightforward)
    
loop:
    cmp %rdi, %rax                # i >= n?
    jge done
    movsd (%rsi,%rax,8), %xmm1    # load x[i]
    mulsd (%rdx,%rax,8), %xmm1    # multiply by y[i]
    addsd %xmm1, %xmm0            # add to accumulator
    inc %rax
    jmp loop
    
done:
    ret
