.globl nrm2
.type nrm2, @function

/*
 * Function: double nrm2(long n, const double *x)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n (number of elements)
 *   rsi = x (pointer to array of doubles)
 * 
 * Return value (in xmm0):
 *   The L2 norm: sqrt(sum of x[i]^2 for i in 0..n-1)
 */

nrm2:
    # Initialize sum to zero
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 accumulates sum of squares
    vxorpd  %ymm1, %ymm1, %ymm1    # ymm1 accumulates sum of squares (second accumulator)
    
    # Calculate number of 8-element chunks (2 ymm registers * 4 doubles each)
    mov     %rdi, %rax
    shr     $3, %rax               # rax = n / 8
    test    %rax, %rax
    jz      .L_remainder_check
    
    # Process 8 elements at a time
    xor     %rcx, %rcx             # rcx = byte offset into array
    
.L_loop_8:
    # Load 4 doubles, square, and accumulate to ymm0
    vmovupd (%rsi, %rcx), %ymm2    # Load 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2    # Square them
    vaddpd  %ymm2, %ymm0, %ymm0    # Add to ymm0
    
    # Load next 4 doubles, square, and accumulate to ymm1
    vmovupd 32(%rsi, %rcx), %ymm2  # Load next 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2    # Square them
    vaddpd  %ymm2, %ymm1, %ymm1    # Add to ymm1
    
    add     $64, %rcx              # Move to next 8 doubles (8 * 8 bytes)
    dec     %rax
    jnz     .L_loop_8
    
.L_remainder_check:
    # Handle remaining elements
    mov     %rdi, %rax
    and     $7, %rax               # rax = n % 8
    test    %rax, %rax
    jz      .L_sum_accumulators
    
    # Check if we have at least 4 remaining elements
    cmp     $4, %rax
    jl      .L_loop_remainder_1
    
    # Process 4 more elements
    vmovupd (%rsi, %rcx), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    
    add     $32, %rcx              # Move to next 4 doubles
    sub     $4, %rax
    test    %rax, %rax
    jz      .L_sum_accumulators
    
.L_loop_remainder_1:
    # Process remaining 1-3 elements one at a time
    vmovsd  (%rsi, %rcx), %xmm2    # Load one double
    vmulsd  %xmm2, %xmm2, %xmm2    # Square it
    vaddsd  %xmm2, %xmm0, %xmm0    # Add to xmm0
    
    add     $8, %rcx
    dec     %rax
    jnz     .L_loop_remainder_1
    
.L_sum_accumulators:
    # Sum ymm0 and ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    # Now sum the 4 doubles within ymm0
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm1
    # Add to low 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # Sum the two doubles in xmm0
    # Shuffle to get second element into position
    vpermilpd $1, %xmm0, %xmm1
    # Add them
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    # Zero the upper bits and return
    vzeroupper
    ret
