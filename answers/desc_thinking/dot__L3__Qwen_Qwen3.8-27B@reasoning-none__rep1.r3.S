    .file   "dot.S"
    .globl  dot
    .type   dot, @function

dot:
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    #   return in %xmm0 (low double)

    # Check if n == 0 (though problem says n >= 1, be safe)
    test    %rdi, %rdi
    jz      .Lreturn_zero

    # Initialize accumulator to 0.0
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0.0 (all 4 doubles)

    # Save values to callee-saved / temporary registers
    mov     %rsi, %r8      # r8 = x pointer
    mov     %rdx, %r9      # r9 = y pointer
    mov     %rdi, %r10     # r10 = n

    # Compute number of full groups of 4 and remainder
    # n_groups = n >> 2
    # n_rem = n & 3
    mov     %r10, %r11
    shr     $2, %r11       # r11 = n / 4
    and     $3, %r10       # r10 = n % 4

    # Process full groups of 4 using AVX
    test    %r11, %r11
    jz      .Lhandle_rem

.Lloop4:
    # Load 4 doubles from x (32 bytes)
    vmovupd (%r8), %ymm1
    # Load 4 doubles from y (32 bytes)
    vmovupd (%r9), %ymm2
    # Multiply element-wise: ymm1 = ymm1 * ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    # Accumulate: ymm0 += ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointers by 32 bytes (4 doubles * 8 bytes)
    add     $32, %r8
    add     $32, %r9
    dec     %r11
    jnz     .Lloop4

.Lhandle_rem:
    # Handle remaining 0-3 elements scalarly
    test    %r10, %r10
    jz      .Lhorizontal_add

.Lscalar_loop:
    # Load one double from x
    vmovsd  (%r8), %xmm1
    # Load one double from y
    vmovsd  (%r9), %xmm2
    # Multiply
    vmulsd  %xmm2, %xmm1, %xmm1
    # Accumulate (only low double of xmm0)
    addsd   %xmm1, %xmm0

    # Advance pointers by 8 bytes
    add     $8, %r8
    add     $8, %r9
    dec     %r10
    jnz     .Lscalar_loop

.Lhorizontal_add:
    # ymm0 has 4 partial sums in its 4 lanes
    # We need to add all 4 lanes together to get the final scalar result
    # Extract high 128 bits: xmm1 = [ymm0.hi]
    # Extract low 128 bits: xmm2 = [ymm0.lo]
    
    # Use vpermilpd to shuffle and add
    # Simpler: use vextractf128 to get high part, then addpd the two 128-bit halves
    
    # Get high 128 bits of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Low 128 bits are already in xmm0
    # Add them: xmm0 = xmm0 + xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # Now xmm0 has 2 partial sums (elements 0+1 and 2+3 roughly, but actually 
    # after the loop, ymm0[0]=sum of x[0]*y[0]+x[4]*y[4]+..., ymm0[1]=sum of x[1]*y[1]+..., etc.)
    # So we need to add the two 64-bit halves of xmm0
    # Shuffle: get element 1 into a temp, add to element 0
    
    # Use shufpd to swap elements: xmm1 = [xmm0[1], xmm0[1]] (or similar)
    # Actually, let's do: 
    #   vshufpd $1, %xmm0, %xmm0, %xmm1  -> xmm1[0] = xmm0[1], xmm1[1] = xmm0[0]
    #   then add: xmm0 = xmm0 + xmm1, and take xmm0[0]
    
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # Now the answer is in the low 64 bits of xmm0
    vzeroupper
    ret

.Lreturn_zero:
    vzeroupper
    ret

    .size   dot, .-dot
