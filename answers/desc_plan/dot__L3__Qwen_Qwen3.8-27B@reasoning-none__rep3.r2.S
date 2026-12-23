    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    # rdi = n
    # rsi = x
    # rdx = y
    
    # Move n to a working register
    mov     %rdi, %r8
    
    # Zero out accumulators xmm1, xmm2, xmm3, xmm4
    pxor    %xmm1, %xmm1
    pxor    %xmm2, %xmm2
    pxor    %xmm3, %xmm3
    pxor    %xmm4, %xmm4
    
    # Main vectorized loop: process 4 doubles per iteration
    # Loop while r8 >= 4
    cmp     $4, %r8
    jb      .scalar_loop  # if r8 < 4, go to scalar

.Lmain_loop:
    # Load 2 doubles from x (x[i], x[i+1]) into xmm0
    movupd  (%rsi), %xmm0
    # Load 2 doubles from y (y[i], y[i+1]) into xmm5
    movupd  (%rdx), %xmm5
    # Multiply and accumulate into xmm1
    mulpd   %xmm5, %xmm0
    addpd   %xmm0, %xmm1
    
    # Load next 2 doubles from x (x[i+2], x[i+3]) into xmm0
    movupd  16(%rsi), %xmm0
    # Load next 2 doubles from y (y[i+2], y[i+3]) into xmm5
    movupd  16(%rdx), %xmm5
    # Multiply and accumulate into xmm2
    mulpd   %xmm5, %xmm0
    addpd   %xmm0, %xmm2
    
    # Advance pointers by 32 bytes (4 doubles)
    add     $32, %rsi
    add     $32, %rdx
    # Decrement counter by 4
    sub     $4, %r8
    
    # Check if we can do another iteration
    cmp     $4, %r8
    jae     .Lmain_loop

.scalar_loop:
    # Process remaining 1, 2, or 3 elements
    # Loop while r8 > 0
    test    %r8, %r8
    je      .Lreduction  # if r8 == 0, skip to reduction

.Lscalar_loop:
    # Load one double from x
    movsd   (%rsi), %xmm0
    # Load one double from y
    movsd   (%rdx), %xmm5
    # Multiply
    mulsd   %xmm5, %xmm0
    # Add to accumulator xmm3 (lane 0)
    addsd   %xmm0, %xmm3
    
    # Advance pointers by 8 bytes
    add     $8, %rsi
    add     $8, %rdx
    # Decrement counter
    dec     %r8
    
    # Check if more elements
    test    %r8, %r8
    jnz     .Lscalar_loop

.Lreduction:
    # Reduce xmm1, xmm2, xmm3, xmm4 into a single value in xmm0
    
    # First, sum pairs
    addpd   %xmm1, %xmm2   # xmm2 = xmm1 + xmm2
    addpd   %xmm3, %xmm4   # xmm4 = xmm3 + xmm4
    
    # Sum the remaining two
    addpd   %xmm2, %xmm4   # xmm4 = (xmm1+xmm2) + (xmm3+xmm4)
    
    # Now xmm4 contains [low_lane_sum, high_lane_sum]
    # Use haddpd to sum the two lanes
    haddpd  %xmm4, %xmm4   # xmm4 = [low+high, low+high]
    
    # Move the result (either lane, they are the same) to xmm0
    movupd  %xmm4, %xmm0
    
    ret

    .size dot, .-dot
