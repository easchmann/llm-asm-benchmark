.globl nrm2

.section .text
nrm2:
    # rdi = n (length)
    # rsi = x (pointer to array of doubles)
    # return value in xmm0 (double)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .return_zero
    
    # Initialize sum of squares to zero
    vxorpd %xmm0, %xmm0, %xmm0     # xmm0 = 0.0 (accumulator for sum)
    
    # Handle scalar part if n is not divisible by 4
    mov %rdi, %rax
    and $3, %rax                    # rax = n % 4
    
    # Process main loop in groups of 4 doubles using AVX2
    mov %rdi, %rcx
    shr $2, %rcx                    # rcx = n / 4 (number of iterations)
    
    cmp $0, %rcx
    je .handle_remainder
    
.loop_4:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1           # ymm1 = [x[0], x[1], x[2], x[3]]
    
    # Multiply each element by itself
    vmulpd %ymm1, %ymm1, %ymm2      # ymm2 = [x[0]^2, x[1]^2, x[2]^2, x[3]^2]
    
    # Add to accumulator (need to convert ymm to xmm for xmm0)
    vextractf128 $0, %ymm2, %xmm3   # xmm3 = lower 128 bits
    vextractf128 $1, %ymm2, %xmm4   # xmm4 = upper 128 bits
    
    vaddpd %xmm3, %xmm0, %xmm0      # Add lower pair
    vaddpd %xmm4, %xmm0, %xmm0      # Add upper pair
    
    # Move to next 4 elements
    add $32, %rsi                   # rsi += 4 * sizeof(double)
    dec %rcx
    jnz .loop_4
    
.handle_remainder:
    # Process remaining elements (0-3)
    mov %rdi, %rcx
    and $3, %rcx                    # rcx = n % 4
    
.loop_scalar:
    cmp $0, %rcx
    je .compute_sqrt
    
    # Load one double
    movsd (%rsi), %xmm1             # xmm1 = x[i]
    
    # Multiply by itself
    mulsd %xmm1, %xmm1              # xmm1 = x[i]^2
    
    # Add to accumulator
    addsd %xmm1, %xmm0              # xmm0 += x[i]^2
    
    # Move to next element
    add $8, %rsi
    dec %rcx
    jnz .loop_scalar
    
.compute_sqrt:
    # Take square root of the sum
    sqrtsd %xmm0, %xmm0             # xmm0 = sqrt(xmm0)
    ret
    
.return_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
