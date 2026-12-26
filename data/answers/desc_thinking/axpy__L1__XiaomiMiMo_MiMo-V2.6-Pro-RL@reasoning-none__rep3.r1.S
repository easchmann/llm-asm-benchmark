    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Function prologue (no stack frame needed)
    #
    # Arguments at function entry:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double *)
    #   rdx = y (double *)

    # Check if n is zero (defensive check)
    testq   %rdi, %rdi
    jz      .Lreturn

    # Broadcast scalar 'a' to all 4 lanes of ymm1 (AVX2)
    vbroadcastsd %ymm1, %xmm0
    
    # Calculate number of vector iterations (n / 4)
    movq    %rdi, %rcx
    shrq    $2, %rcx
    
    # If there are no full blocks (n < 4), jump to scalar setup
    testq   %rcx, %rcx
    jz      .Lscalar_loop_setup

    # --- Vector Loop ---
.Lvector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm2    # ymm2 = x[i..i+3]
    vmovupd (%rdx), %ymm3    # ymm3 = y[i..i+3]
    
    # Compute a * x[i..i+3] + y[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm4   # ymm4 = a * x
    vaddpd  %ymm3, %ymm4, %ymm4   # ymm4 += y
    
    # Store result back to y
    vmovupd %ymm4, (%rdx)
    
    # Advance pointers by 32 bytes (4 * 8 bytes)
    addq    $32, %rsi
    addq    $32, %rdx
    
    # Decrement loop counter and jump
    decq    %rcx
    jnz     .Lvector_loop
    
.Lscalar_loop_setup:
    # Calculate remainder count: n % 4
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .Lfinish
    
.Lscalar_loop:
    # Scalar processing for remainder elements
    movsd   (%rsi), %xmm2   # xmm2 = x[i]
    movsd   (%rdx), %xmm3   # xmm3 = y[i]
    
    # Compute a * x[i] + y[i]
    vmulsd  %xmm2, %xmm0, %xmm4  # xmm4 = a * x[i]
    vaddsd  %xmm3, %xmm4, %xmm4  # xmm4 += y[i]
    
    # Store result
    movsd   %xmm4, (%rdx)
    
    # Advance pointers by 8 bytes
    addq    $8, %rsi
    addq    $8, %rdx
    
    # Decrement remainder counter
    decq    %rcx
    jnz     .Lscalar_loop

.Lfinish:
    # Clear upper 128 bits of YMM registers to avoid AVX-SSE transition penalties
    vzeroupper
    
.Lreturn:
    ret
    .size axpy, .-axpy
