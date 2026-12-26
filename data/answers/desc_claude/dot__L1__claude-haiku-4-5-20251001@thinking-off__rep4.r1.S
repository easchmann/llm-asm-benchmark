.globl dot
.type dot, @function

dot:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # return value in xmm0 (double)
    
    # Use AVX2 for vectorized computation
    # We'll process 4 doubles at a time (256-bit AVX)
    
    vpxor %ymm1, %ymm1, %ymm1  # 256-bit accumulator for 4 doubles
    
    mov %rdi, %rcx          # rcx = n (loop counter for 4-element chunks)
    shr $2, %rcx            # rcx = n / 4
    
    # Process 4 doubles at a time
    test %rcx, %rcx
    jz .L_remainder
    
.L_loop_4:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm2
    # Load 4 doubles from y
    vmovupd (%rdx), %ymm3
    # Multiply and add to accumulator
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Move to next 4 elements (4 * 8 bytes = 32 bytes)
    add $32, %rsi
    add $32, %rdx
    
    dec %rcx
    jnz .L_loop_4
    
.L_remainder:
    # Handle remaining elements (0-3)
    mov %rdi, %rcx
    and $3, %rcx            # rcx = n % 4
    
    # First, reduce the 4-element YMM accumulator to a scalar
    # ymm1 contains 4 doubles, sum them horizontally
    vperm2f128 $1, %ymm1, %ymm1, %ymm2  # extract upper 128 bits to ymm2
    vaddpd %ymm1, %ymm2, %ymm2          # add upper and lower 128-bit halves
    vhaddpd %ymm2, %ymm2, %ymm2         # horizontal add within 128-bit result
    vmovsd %xmm2, %xmm0                 # move result to xmm0
    
    # Process remaining 1-3 elements
    test %rcx, %rcx
    jz .L_done
    
.L_loop_remainder:
    movsd (%rsi), %xmm2     # load x[i]
    movsd (%rdx), %xmm3     # load y[i]
    mulsd %xmm3, %xmm2      # x[i] * y[i]
    addsd %xmm2, %xmm0      # add to accumulator
    
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .L_loop_remainder
    
.L_done:
    # Ensure xmm0 is in the right state (it should be)
    vzeroupper              # clear upper bits of YMM registers
    ret
