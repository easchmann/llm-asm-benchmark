# double nrm2(long n, const double *x)
# rdi = n, rsi = x
# Returns result in xmm0

    .text
    .globl nrm2
    .p2align 4

nrm2:
    # Save callee-saved registers
    pushq   %r12
    pushq   %r13

    # Initialize
    movq    %rdi, %r12        # r12 = n (loop counter)
    movq    %rsi, %r13        # r13 = x (data pointer)

    # Zero the accumulator
    vxorps  %ymm0, %ymm0, %ymm0

    # Check if we have at least 4 elements for the vector loop
    cmpq    $4, %r12
    jl      .Ltail            # If n < 4, skip to tail

.Lvector_loop:
    # Load 4 doubles (32 bytes)
    vmovupd %ymm1, (%r13)
    # Square each element
    vmulpd  %ymm1, %ymm1, %ymm1
    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0
    # Update pointer and counter
    addq    $32, %r13
    subq    $4, %r12
    # Check if we can continue
    cmpq    $4, %r12
    jge     .Lvector_loop

.Ltail:
    # Process remaining elements (0 to 3)
    testq   %r12, %r12
    je      .Lreduce          # If n == 0, skip to reduction

.Ltail_loop:
    # Load one double, zeroing upper bits of ymm1
    # First zero ymm1, then load the double into the low 64 bits
    vxorps  %ymm1, %ymm1, %ymm1
    vmovsd  %xmm1, (%r13)
    # Square it
    vmulpd  %ymm1, %ymm1, %ymm1
    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0
    # Update pointer and counter
    addq    $8, %r13
    decq    %r12
    jnz     .Ltail_loop

.Lreduce:
    # Reduce the 4 lanes of ymm0 to a single scalar
    # ymm0 contains [s0, s1, s2, s3] (4 doubles)
    # Step 1: Add lower 128 bits with upper 128 bits
    # Use vpermilpd to swap: ymm2 = [s2, s3, s0, s1]
    vpermilpd $0x30, %ymm0, %ymm2
    vaddpd    %ymm2, %ymm0, %ymm0    # ymm0 = [s0+s2, s1+s3, s0+s2, s1+s3]
    
    # Now we just need the lower 128 bits: xmm0 = [s0+s2, s1+s3]
    # Add the two 64-bit halves
    vshufpd   $0x1, %xmm0, %xmm0, %xmm1  # xmm1 = [s1+s3, s0+s2]
    vaddpd    %xmm1, %xmm0, %xmm0        # xmm0 = [s0+s2+s1+s3, ...]
    
    # Take square root and store in xmm0
    vsqrtsd   %xmm0, %xmm0, %xmm0
    
    # Restore registers
    popq      %r13
    popq      %r12
    ret
