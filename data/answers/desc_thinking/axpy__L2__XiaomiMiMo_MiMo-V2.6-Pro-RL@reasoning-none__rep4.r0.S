    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    # rdi: n (long)
    # xmm0: a (double)
    # rsi: x (const double *)
    # rdx: y (double *)

    # Check if n == 0 (though requirement says n >= 1, it's good practice)
    testq   %rdi, %rdi
    jle     .Ldone

    # Broadcast scalar 'a' into a 4-lane YMM register
    vbroadcastsd %xmm0, %ymm1  
    
    # Move the count into rcx for the loop
    movq    %rdi, %rcx
    
    # We will process 4 elements at a time. 
    # We need to handle the tail (remainder) if n is not a multiple of 4.
    
    movq    %rdi, %r8       # Save original n
    andq    $3, %r8         # r8 = n % 4 (remainder count)
    shrq    $2, %rdi        # rdi = n / 4 (count of 4-element blocks)
    
    testq   %rdi, %rdi
    jz      .Lremainder     # If n < 4, skip to remainder

.Lloop_vector:
    vmovupd (%rsi), %ymm2   # Load 4 doubles from x
    vmovupd (%rdx), %ymm3   # Load 4 doubles from y
    vfmadd231pd %ymm1, %ymm2, %ymm3 # y = a*x + y (FMA: ymm3 = ymm1*ymm2 + ymm3)
    vmovupd %ymm3, (%rdx)   # Store result to y
    
    addq    $32, %rsi       # Advance x pointer by 4 * 8 bytes
    addq    $32, %rdx       # Advance y pointer by 4 * 8 bytes
    
    decq    %rdi
    jnz     .Lloop_vector

.Lremainder:
    # Process remaining elements (0 to 3)
    testq   %r8, %r8
    jz      .Ldone

.Lloop_scalar:
    vmovsd  (%rsi), %xmm2   # Load one double from x
    vmovsd  (%rdx), %xmm3   # Load one double from y
    vfmadd231sd %xmm1, %xmm2, %xmm3 # y = a*x + y
    vmovsd  %xmm3, (%rdx)   # Store result to y
    
    addq    $8, %rsi
    addq    $8, %rdx
    
    decq    %r8
    jnz     .Lloop_scalar

.Ldone:
    # Clean up upper YMM registers to avoid AVX-SSE transition penalties
    vzeroupper
    ret
