.globl dot
dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    # Returns: xmm0 (dot product as double)
    
    vpxor %ymm0, %ymm0, %ymm0    # Initialize accumulator to 0
    
    # Check if n < 4
    cmp $4, %rdi
    jl .scalar_loop_start
    
    # Vector loop: process 4 doubles per iteration
    mov %rdi, %rcx
    shr $2, %rcx                 # rcx = n / 4
    
.vec_loop:
    vmovupd (%rsi), %ymm1        # Load x[i:i+3]
    vmovupd (%rdx), %ymm2        # Load y[i:i+3]
    vmulpd %ymm1, %ymm2, %ymm1   # ymm1 = x * y
    vaddpd %ymm1, %ymm0, %ymm0   # Accumulate
    
    add $32, %rsi                # Move to next 4 elements (4*8 bytes)
    add $32, %rdx
    dec %rcx
    jnz .vec_loop
    
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1  # Extract upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0     # Add upper and lower halves
    movapd %xmm0, %xmm1            # Copy for shuffle
    shufpd $1, %xmm1, %xmm1        # Swap the two doubles
    addsd %xmm1, %xmm0             # Final sum of the two values
    
    # Calculate remainder: n % 4
    and $3, %rdi

.scalar_loop_start:
    test %rdi, %rdi
    jz .done
    
.scalar_loop:
    movsd (%rsi), %xmm1          # Load x[i]
    movsd (%rdx), %xmm2          # Load y[i]
    mulsd %xmm1, %xmm2           # Multiply
    addsd %xmm2, %xmm0           # Accumulate
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .scalar_loop
    
.done:
    vzeroupper                   # Clear upper 128 bits of YMM registers
    ret
