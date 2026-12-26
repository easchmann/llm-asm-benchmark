.text
.globl scal
.type scal, @function
scal:
    # System V AMD64 ABI:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Save scalar 'a' in xmm2 for the scalar cleanup loop
    vmovsd  %xmm0, %xmm2

    # Broadcast scalar 'a' to all 4 lanes of ymm1 (AVX2)
    vbroadcastsd  %xmm2, %ymm1

    # Check if we have at least 16 elements for the unrolled loop
    cmpq    $16, %rdi
    jl      .Ltail_vector

.Lmain_loop:
    # Process 16 elements (4 x YMM registers) per iteration
    # Iteration 1
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)

    # Iteration 2
    vmovupd 32(%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 32(%rsi)

    # Iteration 3
    vmovupd 64(%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 64(%rsi)

    # Iteration 4
    vmovupd 96(%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 96(%rsi)

    addq    $128, %rsi      # Advance pointer by 16 * 8 bytes
    subq    $16, %rdi       # Decrement count by 16
    cmpq    $16, %rdi
    jge     .Lmain_loop

.Ltail_vector:
    # Process remaining elements in chunks of 4 (YMM)
    cmpq    $4, %rdi
    jl      .Lscalar

.Lvector_loop:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvector_loop

.Lscalar:
    # Process remaining 0-3 elements (scalar SSE2)
    testq   %rdi, %rdi
    jz      .Lend

.Lscalar_loop:
    vmovsd  (%rsi), %xmm0       # Load x[i]
    vmulsd  %xmm2, %xmm0, %xmm0 # Multiply by a (xmm2)
    vmovsd  %xmm0, (%rsi)       # Store result
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    # Clear upper YMM state to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size scal, .-scal
