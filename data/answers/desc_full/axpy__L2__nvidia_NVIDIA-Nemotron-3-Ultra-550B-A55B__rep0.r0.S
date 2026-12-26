.section .text
.globl axpy
.type axpy, @function
axpy:
    # System V AMD64 calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Check if n < 4
    cmpq    $3, %rdi
    jbe     .L_cleanup

.L_vector_loop:
    # Load 4 elements from x (unaligned)
    vmovupd (%rsi), %ymm1
    # Load 4 elements from y (unaligned)
    vmovupd (%rdx), %ymm2

    # ymm1 = x * a
    vmulpd  %ymm0, %ymm1, %ymm1
    # ymm1 = ymm1 + y
    vaddpd  %ymm2, %ymm1, %ymm1

    # Store result to y
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 4 * 8 = 32 bytes
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement n by 4
    subq    $4, %rdi

    # Loop while n >= 4
    cmpq    $3, %rdi
    ja      .L_vector_loop

.L_cleanup:
    # Handle remaining 0-3 elements
    testq   %rdi, %rdi
    je      .L_done

    # Handle 2 elements using SSE (xmm registers)
    cmpq    $2, %rdi
    jb      .L_scalar_1

    vmovupd (%rsi), %xmm1
    vmovupd (%rdx), %xmm2
    vmulpd  %xmm0, %xmm1, %xmm1  # xmm0 holds 'a' in low 64 bits (from vbroadcastsd)
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovupd %xmm1, (%rdx)

    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi

.L_scalar_1:
    # Handle last element (if n was odd)
    testq   %rdi, %rdi
    je      .L_done

    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)

.L_done:
    # Clear upper YMM state to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size axpy, .-axpy
