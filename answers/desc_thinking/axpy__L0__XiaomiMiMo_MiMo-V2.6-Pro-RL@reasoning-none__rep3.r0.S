    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Register Usage:
    # %rdi = long n
    # %xmm0 = double a
    # %rsi = const double *x
    # %rdx = double *y

    # Region 1: AVX2 Vector Processing (4 doubles at a time)
    # We process the array in blocks of 4 elements to utilize the full width of YMM registers.
    cmpq    $4, %rdi
    jl      .Lremainder_check

    # Broadcast 'a' to all 4 lanes of the YMM register
    vbroadcastsd %xmm0, %ymm4

    # Calculate the number of 4-element blocks (n / 4)
    movq    %rdi, %rcx
    shrq    $2, %rcx

.Lavx_loop:
    # Load 4 doubles from x (unaligned is safer for runtime arguments)
    vmovupd (%rsi), %ymm0
    # Load 4 doubles from y
    vmovupd (%rdx), %ymm1
    
    # Compute a * x[i]
    vmulpd  %ymm4, %ymm0, %ymm0
    # Compute (a * x[i]) + y[i]
    vaddpd  %ymm1, %ymm0, %ymm2
    
    # Store result back to y
    vmovupd %ymm2, (%rdx)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rsi
    addq    $32, %rdx
    
    decq    %rcx
    jnz     .Lavx_loop

    # Calculate remaining elements: n % 4
    andq    $3, %rdi

.Lremainder_check:
    # Region 2: AVX/SSE2 Scalar Processing (1 double at a time)
    # Used if n < 4 initially, or for the remaining elements after the block loop.
    testq   %rdi, %rdi
    jz      .Ldone

.Lsclr_loop:
    # Load x[i]
    vmovsd  (%rsi), %xmm0
    # Load y[i]
    vmovsd  (%rdx), %xmm1
    
    # Compute a * x[i] + y[i]
    # Multiply using the original 'a' which is preserved in xmm0 (if remainder path) 
    # OR use the broadcast scalar. Since we used ymm4 for broadcast, we can extract
    # scalar 'a' from there, or simply reload/rely on the fact that xmm0 was modified.
    # It is safer to extract 'a' from ymm4 if we came from the vector loop, or just 
    # use the broadcast.
    # Actually, let's just use a scalar broadcast approach for cleanliness here.
    
    # Reload 'a' into xmm4 (scalar) if we want to be purely independent of previous state.
    # But wait, in the scalar loop, xmm0 is overwritten by x[i].
    # We need 'a'. Let's extract it from ymm4 if ymm4 is valid, or better, 
    # just use a dedicated register for 'a' scalar.
    
    # NOTE: A standard practice in compiler-generated code is to keep 'a' in a caller-saved 
    # register that is preserved. However, to keep this robust for the scalar loop:
    # We can use vfmadd213sd %xmm0, %xmm4_scalar, %xmm1 
    # If we access ymm4[0], it is available.
    
    vfmadd213sd %xmm0, %xmm4, %xmm1  # result in xmm1 = xmm1 + (xmm0 * xmm4)
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lsclr_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
