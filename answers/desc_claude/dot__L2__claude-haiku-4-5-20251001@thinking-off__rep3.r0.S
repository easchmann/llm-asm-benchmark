.globl dot
.text
.align 16
dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # rdx = y (pointer to double array)
    
    # Return value in xmm0 (first double)
    
    # Handle n < 1 (though spec says n >= 1)
    cmp $0, %rdi
    jle .Lzero
    
    # Initialize accumulator to zero
    xorpd %xmm0, %xmm0      # xmm0 = 0.0
    
    # Check if we can do AVX2 (4 doubles at a time)
    cmp $4, %rdi
    jl .Lscalar_loop
    
.Lavx2_loop:
    # Process 4 doubles at a time using AVX2
    # ymm0 accumulates sums
    # We'll use ymm1 for x values, ymm2 for y values
    
    cmp $4, %rdi
    jl .Lscalar_cleanup
    
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1   # ymm1 = [x[0], x[1], x[2], x[3]]
    vmovupd (%rdx), %ymm2   # ymm2 = [y[0], y[1], y[2], y[3]]
    
    # Multiply and add
    vmulpd %ymm1, %ymm2, %ymm1  # ymm1 = x[i] * y[i]
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 += ymm1
    
    # Move to next 4 elements
    add $32, %rsi           # rsi += 4 * 8
    add $32, %rdx           # rdx += 4 * 8
    sub $4, %rdi            # rdi -= 4
    
    jmp .Lavx2_loop
    
.Lscalar_cleanup:
    # Convert ymm0 to xmm0 by adding the upper and lower halves
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    
    # Now xmm0 has partial sums in [0] and [1]
    # We still need to sum these two values
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1    # xmm1 = [xmm0[1], xmm0[0]]
    addpd %xmm1, %xmm0        # xmm0[0] = xmm0[0] + xmm0[1]
    
.Lscalar_loop:
    # Process remaining elements one at a time
    cmp $0, %rdi
    jle .Ldone
    
    # Load one double from x and y
    movsd (%rsi), %xmm1     # xmm1 = x[i]
    movsd (%rdx), %xmm2     # xmm2 = y[i]
    
    # Multiply and add
    mulsd %xmm2, %xmm1      # xmm1 = x[i] * y[i]
    addsd %xmm1, %xmm0      # xmm0 += x[i] * y[i]
    
    # Move to next element
    add $8, %rsi            # rsi += 8
    add $8, %rdx            # rdx += 8
    dec %rdi                # rdi -= 1
    
    jmp .Lscalar_loop
    
.Lzero:
    xorpd %xmm0, %xmm0
    
.Ldone:
    # Clear upper bits of ymm0 to avoid state leakage
    vzeroupper
    ret
