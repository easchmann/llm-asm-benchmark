.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # Return value in xmm0 (double)
    
    # Initialize accumulator to zero
    xorpd %xmm0, %xmm0
    
    # Check if n is zero (though spec says n >= 1)
    mov %rdi, %rcx
    test %rcx, %rcx
    jz .take_sqrt
    
    # Process pairs of doubles (16 bytes at a time)
    shr $1, %rcx                    # rcx = n / 2
    test %rcx, %rcx
    jz .handle_single
    
.loop_pairs:
    # Load 2 consecutive doubles
    movupd (%rsi), %xmm1
    # Square both elements
    mulpd %xmm1, %xmm1
    # Add to accumulator
    addpd %xmm1, %xmm0
    
    # Advance pointer to next pair (2 * 8 bytes)
    add $16, %rsi
    dec %rcx
    jnz .loop_pairs
    
    # Check if n is odd (there's a remainder element)
    test %rdi, $1
    jz .horizontal_sum
    
.handle_single:
    # Load and process the single remaining element
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
.horizontal_sum:
    # Perform horizontal sum of two 64-bit values in xmm0
    # xmm0 = [a, b] where a = sum of even-indexed squares, b = sum of odd-indexed squares
    # We need a + b as the result
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1        # Shuffle: xmm1 = [b, a]
    addpd %xmm1, %xmm0              # xmm0[0] = a + b
    
.take_sqrt:
    # Compute square root of accumulated sum
    sqrtsd %xmm0, %xmm0
    ret
