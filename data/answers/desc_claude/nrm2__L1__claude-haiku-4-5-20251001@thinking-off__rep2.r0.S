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
 * 
 * Strategy:
 *   1. Use AVX2 to process 4 doubles at a time (256-bit registers)
 *   2. Accumulate sum of squares in xmm0-xmm3 (4 accumulators to reduce dependency chains)
 *   3. Handle remainder elements one at a time
 *   4. Sum the 4 accumulators
 *   5. Take the square root
 */

nrm2:
    # Check if n <= 0 (shouldn't happen per spec, but be safe)
    test    %rdi, %rdi
    jle     .L_handle_small
    
    # Initialize accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0 for sum of squares
    vxorpd  %ymm1, %ymm1, %ymm1    # ymm1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2    # ymm2 = 0
    vxorpd  %ymm3, %ymm3, %ymm3    # ymm3 = 0
    
    # Calculate how many full 16-element blocks we can process
    # (4 ymm registers * 4 doubles per ymm = 16 doubles per iteration)
    mov     %rdi, %rax
    shr     $4, %rax               # rax = n / 16
    test    %rax, %rax
    jz      .L_remainder_check
    
    # Process 16 elements at a time
    xor     %rcx, %rcx             # rcx = current index
    
.L_loop_16:
    # Load 4 doubles into ymm4, compute squares, add to accumulator
    vmovupd 0(%rsi, %rcx, 8), %ymm4   # Load 4 doubles
    vmulpd  %ymm4, %ymm4, %ymm4       # Square them
    vaddpd  %ymm4, %ymm0, %ymm0       # Add to ymm0
    
    vmovupd 32(%rsi, %rcx, 8), %ymm4  # Load next 4 doubles
    vmulpd  %ymm4, %ymm4, %ymm4       # Square them
    vaddpd  %ymm4, %ymm1, %ymm1       # Add to ymm1
    
    vmovupd 64(%rsi, %rcx, 8), %ymm4  # Load next 4 doubles
    vmulpd  %ymm4, %ymm4, %ymm4       # Square them
    vaddpd  %ymm4, %ymm2, %ymm2       # Add to ymm2
    
    vmovupd 96(%rsi, %rcx, 8), %ymm4  # Load next 4 doubles
    vmulpd  %ymm4, %ymm4, %ymm4       # Square them
    vaddpd  %ymm4, %ymm3, %ymm3       # Add to ymm3
    
    add     $16, %rcx              # Move to next 16 doubles
    dec     %rax
    jnz     .L_loop_16
    
.L_remainder_check:
    # Handle remaining elements
    mov     %rdi, %rax
    and     $15, %rax              # rax = n % 16
    test    %rax, %rax
    jz      .L_sum_accumulators
    
    # Process remaining elements one at a time
    xor     %r8, %r8               # r8 = counter
    
.L_loop_remainder:
    vmovsd  (%rsi, %rcx, 8), %xmm4    # Load one double
    vmulsd  %xmm4, %xmm4, %xmm4       # Square it
    vaddsd  %xmm4, %xmm0, %xmm0       # Add to xmm0
    
    add     $1, %rcx
    add     $1, %r8
    cmp     %r8, %rax
    jne     .L_loop_remainder
    
.L_sum_accumulators:
    # Sum all accumulators: ymm0 + ymm1 + ymm2 + ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    
    # Now sum the 4 doubles within ymm0
    # Extract each double and add to xmm0 (low 128 bits)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # Sum the two remaining doubles in xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    # Zero the upper bits of xmm0 and return
    vzeroupper
    ret
    
.L_handle_small:
    # For very small n, just process normally
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rcx, %rcx
    
.L_small_loop:
    cmp     %rcx, %rdi
    jle     .L_small_done
    
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    add     $1, %rcx
    jmp     .L_small_loop
    
.L_small_done:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
