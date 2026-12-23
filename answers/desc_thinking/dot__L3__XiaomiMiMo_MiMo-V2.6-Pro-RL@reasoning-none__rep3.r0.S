.text
.globl dot
.type dot, @function

dot:
    # Arguments:
    # rdi: n (long)
    # rsi: const double *x
    # rdx: const double *y

    vxorpd  %ymm4, %ymm4, %ymm4      # Initialize accumulator vector (4 lanes) to 0
    
    movq    %rdi, %rcx               # Copy n to rcx for loop counter
    
    cmpq    $4, %rdi                 # Check if n < 4
    jl      .Lremainder              # Jump to scalar loop if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm0            # Load 4 doubles from x
    vmulpd  (%rdx), %ymm0, %ymm0     # Multiply with 4 doubles from y
    vaddpd  %ymm0, %ymm4, %ymm4      # Accumulate into sum vector
    
    addq    $32, %rsi                # Advance x pointer (4 * 8 bytes)
    addq    $32, %rdx                # Advance y pointer (4 * 8 bytes)
    
    subq    $4, %rdi                 # Decrement counter by 4
    cmpq    $4, %rdi                 # Check if 4 or more elements remain
    jge     .Lvector_loop

.Lremainder:
    # At this point, 0 <= rdi < 4
    testq   %rdi, %rdi               # Check if any remainder elements exist
    jz      .Lhorizontal_sum

.Lscalar_loop:
    vmovsd  (%rsi), %xmm0            # Load 1 double from x
    vmulsd  (%rdx), %xmm0, %xmm0     # Multiply with 1 double from y
    vaddsd  %xmm0, %xmm4, %xmm4      # Add to the low 64-bit of accumulator
    
    addq    $8, %rsi                 # Advance x pointer
    addq    $8, %rdx                 # Advance y pointer
    
    decq    %rdi                     # Decrement counter
    jnz     .Lscalar_loop

.Lhorizontal_sum:
    # Reduce the 4-lane YMM accumulator into a single scalar
    vextractf128 $1, %ymm4, %xmm1    # Extract upper 128 bits of %ymm4 to %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4      # Add upper 128 bits to lower 128 bits
                                     # %xmm4 now holds pairs of partial sums
    
    vmovhlps %xmm4, %xmm4, %xmm1     # Move upper 64 bits of %xmm4 to lower 64 bits of %xmm1
    vaddsd  %xmm1, %xmm4, %xmm0      # Add high 2 lanes to low 2 lanes
                                     # Result is in %xmm0 (return register)

    vzeroupper                       # Clean up upper YMM state to avoid penalties
    ret

.size dot, .-dot
