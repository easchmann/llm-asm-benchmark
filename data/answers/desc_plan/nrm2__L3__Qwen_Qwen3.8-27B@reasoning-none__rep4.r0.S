# double nrm2(long n, const double *x)
# rdi = n, rsi = x
# Returns result in xmm0

    .text
    .globl nrm2
    .p2align 4

nrm2:
    # Save registers
    pushq   %rbx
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
    # Load one double, zeroing upper bits
    # vmovq loads 64 bits and zeros the rest of the 256-bit register
    vmovq   %ymm1, (%r13)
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
    # vaddpd ymm1, ymm0, [ymm0+16]
    vextracti128 $1, %ymm0, %xmm2    # upper 128 bits
    vextracti128 $0, %ymm0, %xmm1    # lower 128 bits
    vaddpd    %xmm1, %xmm2, %xmm1    # [s0+s2, s1+s3]
    
    # Step 2: Add the two 64-bit halves
    # xmm1 contains [a, b] where a=s0+s2, b=s1+s3
    # We need a+b
    vaddpd    %xmm1, %xmm1, %xmm1    # This doesn't work correctly.
    
    # Let me redo the reduction properly
    # ymm0 = [s0, s1, s2, s3]
    # Unpack low: [s0, s2, s0, s2] in ymm1? No, let's use a simpler approach.
    
    # Actually, the plan suggested:
    # vaddpd ymm1, ymm0, [ymm0+16]  -> [s0+s2, s1+s3, s0+s2, s1+s3]
    # vaddpd xmm2, xmm1, [xmm1+8]   -> [s0+s1+s2+s3, ...]
    
    # Let's implement that correctly with AVX.
    # First, add upper 128 to lower 128:
    vpermilpd $0x30, %ymm0, %ymm2    # [s2, s3, s2, s3]
    vaddpd    %ymm0, %ymm2, %ymm2    # [s0+s2, s1+s3, s0+s2, s1+s3]
    
    # Now we have [A, B, A, B] in ymm2 where A=s0+s2, B=s1+s3
    # We need A+B
    vextracti128 $0, %ymm2, %xmm1    # [A, B]
    # Add the two 64-bit halves of xmm1:
    # xmm1 = [A, B] (as 64-bit doubles)
    # We want A + B
    # We can use vaddpd on the 128-bit value, but we need to add element 0 and element 1
    # vshufpd with mask to swap? Or just:
    # xmm2 = [B, B, A, A]? No.
    
    # Simpler:
    # xmm1 = [A, B]
    # Create xmm2 = [B, A] by swapping:
    vshufpd   $0x01, %xmm1, %xmm1, %xmm2   # [B, A, B, A]? No, shufpd for pd
    # vshufpd $0x01, xmm1, xmm1, xmm2 gives [x1[1], x1[0], x1[1], x1[0]] = [B, A, B, A]
    # Now add:
    vaddpd    %xmm1, %xmm2, %xmm1       # [A+B, B+A, ...]
    
    # Now xmm1[0] contains the total sum
    # Take square root
    vsqrtsd   %xmm1, %xmm1, %xmm0
    
    # Restore registers
    popq      %r13
    popq      %r12
    popq      %rbx
    ret
