.text
.globl axpy
.type axpy, @function
axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # RDI = n
    # XMM0 = a
    # RSI = x
    # RDX = y

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd    %xmm0, %ymm0

    # If n < 4, skip vector loop
    cmpq    $3, %rdi
    jbe     .L_scalar_loop

.L_vector_loop:
    # Load 4 doubles from x (unaligned)
    vmovupd (%rsi), %ymm1
    # Load 4 doubles from y (unaligned)
    vmovupd (%rdx), %ymm2

    # ymm1 = a * x
    vmulpd  %ymm0, %ymm1, %ymm1
    # ymm1 = a*x + y
    vaddpd  %ymm2, %ymm1, %ymm1

    # Store 4 doubles to y
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 4*8 = 32 bytes
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement count by 4
    subq    $4, %rdi

    # Continue while n >= 4
    cmpq    $3, %rdi
    ja      .L_vector_loop

.L_scalar_loop:
    # Process remaining 0-3 elements
    testq   %rdi, %rdi
    jz      .L_done

.L_scalar_iter:
    # Load scalar x, y
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2

    # xmm1 = a * x
    vmulsd  %xmm0, %xmm1, %xmm1
    # xmm1 = a*x + y
    vaddsd  %xmm2, %xmm1, %xmm1

    # Store scalar y
    vmovsd  %xmm1, (%rdx)

    # Advance pointers by 8 bytes
    addq    $8, %rsi
    addq    $8, %rdx

    # Decrement count
    decq    %rdi
    jnz     .L_scalar_iter

.L_done:
    # Clean upper YMM state to avoid AVX-SSE transition penalty
    vzeroupper
    ret

.size axpy, .-axpy
