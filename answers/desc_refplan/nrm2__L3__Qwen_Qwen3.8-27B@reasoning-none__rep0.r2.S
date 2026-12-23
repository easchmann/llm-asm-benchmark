    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Return in xmm0
    
    movq $0, %rcx          # index i = 0
    movq %rdi, %rax
    andq $-4, %rax         # rax = n & -4 (number of elements to process in vector loop)
    
    vpxorq %ymm0, %ymm0, %ymm0  # ymm0 = accumulator = 0
    
    # Vector loop: process 4 doubles at a time
    # rax = number of elements to process in vector loop (multiple of 4)
    # Number of iterations = rax / 4
    
    movq %rax, %r11        # r11 = remaining elements to process
    
vec_loop:
    testq %r11, %r11
    jle   vec_done          # if no more elements, skip
    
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
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = upper 128 bits of ymm0
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = lower + upper
    
    # Now xmm0 has [a, b] where a and b are partial sums
    # Add the two lanes
    vshufpd $0x1, %xmm0, %xmm0, %xmm1  # xmm1 = [b, b]
    vaddpd %xmm0, %xmm1, %xmm0         # xmm0 = [a+b, b+b], low lane is total
    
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
    .size nrm2, .-nrm2
