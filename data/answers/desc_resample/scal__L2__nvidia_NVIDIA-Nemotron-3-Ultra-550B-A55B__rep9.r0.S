.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Broadcast scalar 'a' to all 4 lanes of ymm0 (AVX2)
    vbroadcastsd  %xmm0, %ymm0

    # If n < 4, skip vector loop
    cmpq    $3, %rdi
    jbe     .L_scalar_cleanup

.L_vector_loop:
    # Load 4 doubles (32 bytes) unaligned
    vmovupd (%rsi), %ymm1

    # Multiply by broadcasted scalar
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store 4 doubles unaligned
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 32 bytes (4 * 8)
    addq    $32, %rsi

    # Decrement element count by 4
    subq    $4, %rdi

    # Continue while at least 4 elements remain
    cmpq    $4, %rdi
    jge     .L_vector_loop

.L_scalar_cleanup:
    # Handle remaining 0-3 elements
    testq   %rdi, %rdi
    jz      .L_done

.L_scalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .L_scalar_loop

.L_done:
    # Clean up upper YMM state for legacy SSE callers
    vzeroupper
    ret

.size scal, .-scal
