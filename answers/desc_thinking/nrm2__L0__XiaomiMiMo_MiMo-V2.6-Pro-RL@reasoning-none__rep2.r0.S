    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Arguments:
    # %rdi = n (long)
    # %rsi = x (const double *)

    # Check if n is 0 (though specification says n >= 1, we stay safe).
    # If n == 0, return 0.0
    testq   %rdi, %rdi
    jz      .Lreturn_zero

    # Initialize sum registers to 0.0 (positive zero)
    vxorpd  %ymm0, %ymm0, %ymm0        # 4 doubles accumulator

    movq    %rdi, %rcx                 # counter = n
    shrq    $2, %rcx                   # counter = n / 4 (qword count)
    
    # Process 4 doubles at a time
    testq   %rcx, %rcx
    jz      .Lhandle_tail

.Lloop4:
    vmovupd (%rsi), %ymm2              # Load 4 doubles from x: [x0, x1, x2, x3]
    vmulpd  %ymm2, %ymm2, %ymm2        # x[i] * x[i]
    vaddpd  %ymm2, %ymm0, %ymm0        # Sum += result
    addq    $32, %rsi                  # x += 4 (pointer arithmetic: 4 * 8 bytes)
    decq    %rcx                       # counter--
    jnz     .Lloop4

.Lhandle_tail:
    # Handle the remaining elements (n % 4)
    movq    %rdi, %rcx
    andq    $3, %rcx                   # remaining = n % 4
    jz      .Lreduce

.Lloop_tail:
    vmovsd  (%rsi), %xmm2              # Load 1 double
    vmulsd  %xmm2, %xmm2, %xmm2        # x * x
    vaddsd  %xmm2, %xmm0, %xmm0        # Add to the lowest lane of %ymm0/%xmm0
    addq    $8, %rsi                   # x += 1
    decq    %rcx
    jnz     .Lloop_tail

.Lreduce:
    # Hsum of %ymm0 ([s0, s1, s2, s3]) to %xmm0
    # %ymm0 holds the partial sums from the vector loop and the tail loop
    # (the tail sums are in the low 64 bits).
    
    vextractf128 $1, %ymm0, %xmm1      # Get upper 128 bits of ymm0 into xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # xmm0 = [s0+s2, s1+s3] (approx)
    
    vhaddpd %xmm0, %xmm0, %xmm0        # Horizontal add: xmm0 = [s0+s2 + s1+s3, ...]
    # Now the low 64 bits of %xmm0 contains the total sum.

    vsqrtsd %xmm0, %xmm0, %xmm0        # sqrt(sum)

    vzeroupper                       # Clean up upper YMM state
    ret

.Lreturn_zero:
    vxorpd  %ymm0, %ymm0, %ymm0        # Return 0.0
    vzeroupper
    ret

    .size nrm2, .-nrm2
