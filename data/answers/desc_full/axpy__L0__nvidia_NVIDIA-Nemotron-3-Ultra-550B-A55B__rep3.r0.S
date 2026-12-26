.section .text
.globl axpy
.type axpy, @function
axpy:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    # Broadcast scalar 'a' to all lanes of YMM0 (4 doubles) and XMM0 (2 doubles)
    vbroadcastsd    %xmm0, %ymm0

    # Check if n < 16 (threshold for AVX2 loop)
    cmpq    $16, %rdi
    jl      .L_sse_entry

    # Main AVX2 Loop: Process 16 doubles (4 YMM registers) per iteration
    movq    %rdi, %rcx
    shrq    $4, %rcx                # rcx = n / 16

.L_loop_avx2:
    # Load 4 YMM vectors from x (unaligned)
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmovupd 64(%rsi), %ymm3
    vmovupd 96(%rsi), %ymm4

    # Load 4 YMM vectors from y (unaligned)
    vmovupd (%rdx), %ymm5
    vmovupd 32(%rdx), %ymm6
    vmovupd 64(%rdx), %ymm7
    vmovupd 96(%rdx), %ymm8

    # Compute y = a*x + y
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4

    # Store results to y
    vmovupd %ymm1, (%rdx)
    vmovupd %ymm2, 32(%rdx)
    vmovupd %ymm3, 64(%rdx)
    vmovupd %ymm4, 96(%rdx)

    # Advance pointers (16 * 8 = 128 bytes)
    addq    $128, %rsi
    addq    $128, %rdx

    decq    %rcx
    jnz     .L_loop_avx2

    # Calculate remainder (n % 16)
    andq    $15, %rdi
    jz      .L_exit

.L_sse_entry:
    # SSE2 Loop: Process 2 doubles per iteration
    # rdi contains remaining count (0-15 or original n if n<16)
    movq    %rdi, %rcx
    shrq    $1, %rcx                # rcx = count / 2
    jz      .L_scalar_check

.L_loop_sse:
    # Load 2 doubles from x and y
    vmovupd (%rsi), %xmm1
    vmovupd (%rdx), %xmm2

    # Compute y = a*x + y (xmm0 holds [a, a] in low 128 bits)
    vmulpd  %xmm0, %xmm1, %xmm1
    vaddpd  %xmm2, %xmm1, %xmm1

    # Store result
    vmovupd %xmm1, (%rdx)

    addq    $16, %rsi               # 2 * 8 bytes
    addq    $16, %rdx
    decq    %rcx
    jnz     .L_loop_sse

.L_scalar_check:
    # Handle final element if count is odd
    testq   $1, %rdi
    jz      .L_exit

    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

.L_exit:
    # Clean upper YMM state for legacy SSE callers
    vzeroupper
    ret

.size axpy, .-axpy
