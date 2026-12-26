.globl nrm2

.section .text
nrm2:
    # rdi = n (length)
    # rsi = x (pointer to array of doubles)
    # return value in xmm0 (double)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .return_zero
    
    # Initialize sum of squares to zero using ymm accumulator
    vxorpd %ymm0, %ymm0, %ymm0     # ymm0 = [0.0, 0.0, 0.0, 0.0]
    
    # Process main loop in groups of 4 doubles using AVX2
    mov %rdi, %rcx
    shr $2, %rcx                    # rcx = n / 4 (number of iterations)
    
    cmp $0, %rcx
    je .handle_remainder
    
.loop_4:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1           # ymm1 = [x[0], x[1], x[2], x[3]]
    
    # Multiply each element by itself and add to accumulator
    vmulpd %ymm1, %ymm1, %ymm1      # ymm1 = [x[0]^2, x[1]^2, x[2]^2, x[3]^2]
    vaddpd %ymm1, %ymm0, %ymm0      # ymm0 += ymm1
    
    # Move to next 4 elements
    add $32, %rsi                   # rsi += 4 * sizeof(double)
    dec %rcx
    jnz .loop_4
    
.handle_remainder:
    # Process remaining elements (0-3)
    mov %rdi, %rcx
    and $3, %rcx                    # rcx = n % 4
    
    cmp $0, %rcx
    je .horizontal_sum
    
.loop_scalar:
    # Load one double
    movsd (%rsi), %xmm1             # xmm1 = x[i]
    
    # Multiply by itself
    mulsd %xmm1, %xmm1              # xmm1 = x[i]^2
    
    # Add to accumulator (add to lowest element of ymm0)
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0 += x[i]^2
    
    # Move to next element
    add $8, %rsi
    dec %rcx
    jnz .loop_scalar
    
.horizontal_sum:
    # Sum the 4 doubles in ymm0
    # ymm0 = [a, b, c, d], we need a+b+c+d
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [a+c, b+d]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [a+c+b+d, ...]
    
.compute_sqrt:
    # Take square root of the sum
    sqrtsd %xmm0, %xmm0             # xmm0 = sqrt(xmm0)
    ret
    
.return_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
