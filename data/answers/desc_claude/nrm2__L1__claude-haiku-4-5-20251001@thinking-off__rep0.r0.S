.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # Return value in xmm0 (double)
    
    # Initialize sum to 0
    xorpd %xmm0, %xmm0      # xmm0 = 0.0 (will accumulate sum of squares)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .done
    
    # Check if we can process with AVX2 (4 doubles at a time)
    cmp $4, %rdi
    jl .scalar_loop
    
    # AVX2 loop - process 4 doubles at a time
    xorpd %xmm0, %xmm0      # xmm0 = 0.0
    vpxor %ymm1, %ymm1, %ymm1  # ymm1 = 0.0 (sum accumulator for 4 elements)
    
    mov %rdi, %rax          # rax = n
    shr $2, %rax            # rax = n / 4
    
.avx2_loop:
    cmp $0, %rax
    jle .avx2_cleanup
    
    # Load 4 doubles
    vmovupd (%rsi), %ymm2   # ymm2 = [x[i], x[i+1], x[i+2], x[i+3]]
    
    # Multiply by itself and add to sum
    vmulpd %ymm2, %ymm2, %ymm2  # ymm2 = [x[i]^2, x[i+1]^2, x[i+2]^2, x[i+3]^2]
    vaddpd %ymm2, %ymm1, %ymm1  # ymm1 += ymm2
    
    # Move to next 4 elements
    add $32, %rsi           # Move pointer by 4 * 8 bytes
    dec %rax
    jmp .avx2_loop
    
.avx2_cleanup:
    # Horizontal sum of ymm1 into xmm0
    # ymm1 = [a, b, c, d]
    # Extract high 128-bit part
    vextractf128 $1, %ymm1, %xmm2
    # Add low and high parts
    vaddpd %xmm2, %xmm1, %xmm1
    # Now do horizontal sum of xmm1
    # xmm1 = [a+c, b+d]
    movapd %xmm1, %xmm2
    unpckhpd %xmm1, %xmm2   # xmm2 = [b+d, x]
    addsd %xmm2, %xmm1      # xmm1 = a+c + b+d
    movapd %xmm1, %xmm0
    
    # Handle remaining elements (n mod 4)
    mov %rdi, %rax
    and $3, %rax            # rax = n mod 4
    cmp $0, %rax
    je .done
    
.scalar_loop:
    # Process remaining elements one at a time
    cmp $0, %rax
    jle .done
    
    movsd (%rsi), %xmm1     # xmm1 = x[i]
    mulsd %xmm1, %xmm1      # xmm1 = x[i] * x[i]
    addsd %xmm1, %xmm0      # xmm0 += xmm1
    
    add $8, %rsi            # Move to next element
    dec %rax
    jmp .scalar_loop
    
.done:
    # Take square root of the sum
    sqrtsd %xmm0, %xmm0     # xmm0 = sqrt(xmm0)
    
    vzeroupper              # Clear upper bits of ymm registers
    ret
