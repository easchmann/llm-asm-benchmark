    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi: long n
    #   xmm0: double a
    #   rsi: const double *x
    #   rdx: double *y

    # Prepare loop counter (n) and broadcast 'a' to all elements of ymm1
    movq    %rdi, %rcx          # Copy n to rcx for the counter
    vbroadcastsd %xmm0, %ymm1   # Broadcast a to ymm1

.L8_loop:
    cmpq    $8, %rcx
    jl      .L_leftover

    vmovupd (%rsi), %ymm2       # Load x[i..i+7]
    vmulpd  %ymm1, %ymm2, %ymm3 # Multiply by a
    vaddpd  (%rdx), %ymm3, %ymm3# Add y[i..i+7]
    vmovupd %ymm3, (%rdx)       # Store result

    addq    $-8, %rcx
    addq    $64, %rsi
    addq    $64, %rdx
    jmp     .L8_loop

.L_leftover:
    testq   %rcx, %rcx
    jz      .L_done

.L1_loop:
    vmovsd  (%rsi), %xmm2       # Load x[i]
    vmulsd  %xmm0, %xmm2, %xmm2 # Multiply by a
    vaddsd  (%rdx), %xmm2, %xmm2# Add y[i]
    vmovsd  %xmm2, (%rdx)       # Store result

    addq    $-1, %rcx
    addq    $8, %rsi
    addq    $8, %rdx
    jnz     .L1_loop

.L_done:
    # Clear the upper 128 bits of ymm registers to avoid AVX-SSE transition penalties
    vzeroupper
    ret

    .size axpy, .-axpy
