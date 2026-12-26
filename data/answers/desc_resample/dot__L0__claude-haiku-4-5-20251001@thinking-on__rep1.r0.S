.section .text
.globl dot
.type dot, @function

dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    
    # Initialize accumulators
    vxorpd %xmm0, %xmm0, %xmm0  # xmm0 = 0 (scalar accumulator for final result)
    vxorpd %ymm1, %ymm1, %ymm1  # ymm1 = 0 (vector accumulator for 4 doubles)
    
    mov %rdi, %rcx              # rcx = n (counter for remaining elements)
    
.Lvector_loop:
    cmp $4, %rcx
    jl .Lvector_exit
    
    # Load 4 doubles from x and y arrays
    vmovupd (%rsi), %ymm2       # ymm2 = x[i:i+3]
    vmovupd (%rdx), %ymm3       # ymm3 = y[i:i+3]
    
    # Multiply and accumulate
    vmulpd %ymm2, %ymm3, %ymm2  # ymm2 = x[i:i+3] * y[i:i+3]
    vaddpd %ymm1, %ymm2, %ymm1  # ymm1 += ymm2
    
    # Move to next 4 elements
    add $32, %rsi               # rsi += 32 bytes (4 * 8)
    add $32, %rdx               # rdx += 32 bytes
    sub $4, %rcx                # rcx -= 4
    
    jmp .Lvector_loop
    
.Lvector_exit:
    # Reduce ymm1 (4 accumulated sums) to scalar in xmm0
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = high 128 bits of ymm1 (elements 2,3)
    vaddpd %xmm1, %xmm2, %xmm1      # xmm1 = [e0+e2, e1+e3]
    vhaddpd %xmm1, %xmm1, %xmm0     # xmm0[0] = e0+e2+e1+e3
    
.Lscalar:
    # Process remaining elements (0, 1, 2, or 3)
    test %rcx, %rcx
    jz .Lreturn
    
.Lscalar_loop:
    movsd (%rsi), %xmm1         # xmm1 = x[i]
    movsd (%rdx), %xmm2         # xmm2 = y[i]
    
    mulsd %xmm2, %xmm1          # xmm1 *= xmm2
    addsd %xmm1, %xmm0          # xmm0 += xmm1
    
    add $8, %rsi                # rsi += 8
    add $8, %rdx                # rdx += 8
    dec %rcx                    # rcx--
    
    jnz .Lscalar_loop
    
.Lreturn:
    ret

.size dot, .-dot
