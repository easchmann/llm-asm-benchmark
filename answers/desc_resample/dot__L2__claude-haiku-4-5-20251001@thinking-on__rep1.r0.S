.text
.globl dot

dot:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to first vector)
    # rdx = y (pointer to second vector)
    # Return value in xmm0 (lower 64 bits)
    
    vpxor %ymm0, %ymm0, %ymm0      # ymm0 accumulates 4 partial sums
    xorpd %xmm1, %xmm1            # xmm1 accumulates scalar products
    xor %rax, %rax                 # rax = loop index
    
    # Check if n >= 4
    cmp $4, %rdi
    jl .remainder_start
    
.loop:
    # Load 4 doubles from x[rax:rax+4]
    vmovupd (%rsi, %rax, 8), %ymm2
    # Load 4 doubles from y[rax:rax+4]
    vmovupd (%rdx, %rax, 8), %ymm3
    
    # Element-wise multiply
    vmulpd %ymm2, %ymm3, %ymm2
    # Accumulate to ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    
    add $4, %rax                   # rax += 4
    
    # Check if we can do another iteration (rax + 4 <= n)
    lea 4(%rax), %r10
    cmp %r10, %rdi
    jge .loop
    
.remainder_start:
    # Process remaining elements (0-3)
    cmp %rax, %rdi
    je .finish
    
.remainder_loop:
    # Load one double from x and y
    movsd (%rsi, %rax, 8), %xmm2
    movsd (%rdx, %rax, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    add $1, %rax
    cmp %rax, %rdi
    jl .remainder_loop
    
.finish:
    # Horizontal sum of 4 values in ymm0
    # Extract upper 128 bits [d2, d3] to lower 128 bits of ymm2
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm2
    # Add: [d0, d1] + [d2, d3] = [d0+d2, d1+d3]
    vaddpd %xmm2, %xmm0, %xmm0
    # Horizontal add: xmm0[0] = (d0+d2) + (d1+d3)
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Add scalar accumulator xmm1
    addsd %xmm1, %xmm0
    
    ret
