.text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Return in xmm0
    
    # If n == 0, return 0.0 (though spec says n >= 1)
    movq $0, %rcx          # index i = 0
    movq %rdi, %rax
    andq $-4, %rax         # rax = n & -4 (number of elements to process in vector loop)
    
    vpxorq %ymm0, %ymm0, %ymm0  # ymm0 = accumulator = 0
    
    # Vector loop: process 4 doubles at a time
    # i from 0 to rax (exclusive), step 4
    movq %rcx, %r8         # save index in r8 for addressing
    # Actually, let's use a different approach.
    # We'll iterate from 0 to rax-1 step 4, but rax holds count of elements.
    # Let me restructure: use r10 as the limit for the vector loop.
    
    # rax = n & -4, this is the number of elements in the vector part
    # We need i from 0 to rax-1 step 4, so number of iterations = rax/4
    
    # Let's use r11 as the remaining count for vector part
    movq %rax, %r11        # r11 = number of elements to process in vector loop
    
    vec_loop:
    testq $4, %r11
    jle  vec_done          # if r11 < 4, skip (shouldn't happen since rax is multiple of 4)
    
    # Load 4 doubles from x + rcx*8
    vmovupd (%rsi, %rcx, 8), %ymm1   # ymm1 = x[i], x[i+1], x[i+2], x[i+3]
    vmulpd %ymm1, %ymm1, %ymm2       # ymm2 = ymm1 * ymm1 (squares)
    vaddpd %ymm2, %ymm0, %ymm0       # ymm0 += squares
    
    leaq 4(%rcx), %rcx               # i += 4
    subq $4, %r11                     # r11 -= 4
    jmp  vec_loop
    
vec_done:
    # Reduce ymm0 to scalar sum in xmm0
    # ymm0 has [sum0, sum1, sum2, sum3]
    # Add upper 128 bits to lower 128 bits
    vextracthi128 $0, %ymm0, %xmm1   # xmm1 = upper 128 bits of ymm0
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = lower + upper
    
    # Now xmm0 has [a, b] where a and b are partial sums
    # Add the two lanes
    vshufpd $0x1, %xmm0, %xmm0, %xmm1  # xmm1 = [b, b]
    vaddpd %xmm0, %xmm1, %xmm0         # xmm0 = [a+b, b+b] = [total, b+b]
    # Actually, let me think again. We just need the sum of all 4 lanes.
    # After vaddpd of lower and upper: xmm0 = [l0+u0, l1+u1]
    # We want (l0+u0) + (l1+u1)
    
    # Simpler: use vshufpd to get [l1+u1, l1+u1] and add
    # vshufpd $0x1, %xmm0, %xmm0, %xmm1 gives [xmm0[1], xmm0[1], xmm0[1], xmm0[1]]
    # vaddpd %xmm0, %xmm1 gives [xmm0[0]+xmm0[1], xmm0[1]+xmm0[1], ...]
    # The low lane is what we want.
    
    # Now handle scalar tail
    # rcx is now the index where vector loop stopped
    # Process from rcx to n-1
    
    scalar_loop:
    cmpq %rdi, %rcx
    jge  scalar_done
    
    vmovsd (%rsi, %rcx, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    leaq 1(%rcx), %rcx
    jmp  scalar_loop
    
scalar_done:
    # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    vzeroupper
    ret
