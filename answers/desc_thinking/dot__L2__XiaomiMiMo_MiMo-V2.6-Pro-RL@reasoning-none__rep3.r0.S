    .text
    .globl dot
    .type dot, @function

 dot:
    # System V calling convention:
    # rdi = long n
    # rsi = const double *x
    # rdx = const double *y

    # Initialize accumulator to zero
    vpxor   ymm0, ymm0, ymm0

    # Check if n is small enough to skip the vectorized logic
    cmpq    $8, %rdi
    jb      .Lscalar_main

    # --- AVX Vectorized Main Loop ---
    # Process 8 doubles at a time (256-bit / 32 bytes)
    # Calculate the limit address for the vector loop: x + (n - (n % 8))
    movq    %rdi, %r8
    andq    $-8, %r8               # r8 = n (multiple of 8)
    leaq    (%rsi, %r8, 8), %r8    # r8 = end address for vectors
    
.Lvector_loop:
    vmovupd (%rsi), %ymm2          # Load 8 doubles from x
    vmovupd (%rdx), %ymm3          # Load 8 doubles from y
    vmulpd  %ymm2, %ymm3, %ymm3    # Multiply
    vaddpd  %ymm3, %ymm0, %ymm0    # Accumulate
    addq    $32, %rsi
    addq    $32, %rdx
    cmpq    %r8, %rsi
    jb      .Lvector_loop

    # --- Horizontal Reduction ---
    # Sum the 4 lanes of ymm0 into the lower quad (xmm0)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # Sum upper 128 and lower 128
    vunpckhpd %xmm0, %xmm0, %xmm1  # Scalar in lower lane, garbage in upper
    vaddsd  %xmm1, %xmm0, %xmm0    # Sum lower scalar with upper scalar of lower quad

    # --- Scalar Cleanup Loop ---
    # Calculate remaining elements: n % 8
    movq    %rdi, %rcx
    andq    $7, %rcx
    jz      .Ldone                 # If no remainder, skip

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop
    jmp     .Ldone

.Lscalar_main:
    # Used when n < 8. Iterate n times.
    movq    %rdi, %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
