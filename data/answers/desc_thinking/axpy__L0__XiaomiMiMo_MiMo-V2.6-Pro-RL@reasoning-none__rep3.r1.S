    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Register Usage:
    # %rdi = long n
    # %xmm0 = double a
    # %rsi = const double *x
    # %rdx = double *y

    # Broadcast 'a' to all 4 lanes of the YMM register BEFORE we clobber xmm0
    vbroadcastsd %xmm0, %ymm4

    # Save n in %rcx for later remainder calculation
    movq    %rdi, %rcx

    # check if n >= 4
    cmpq    $4, %rdi
    jl      .Lremainder_check

    # Broadcast 'a' to all 4 lanes of the YMM register
    vbroadcastsd %xmm0, %ymm4

    # Calculate the number of 4-element blocks (n / 4)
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

    # result in xmm1 = xmm1 + (xmm0 * xmm4_scalar)
    vfmadd213sd %xmm0, %xmm4, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lsclr_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
