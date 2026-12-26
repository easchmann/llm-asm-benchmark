.text
.globl scal
.type scal, @function
scal:
    # rdi = n (count)
    # xmm0 = a (scalar)
    # rsi = x (pointer to array)

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Check if we have at least 4 elements for vector loop
    cmpq $3, %rdi
    jbe .L_scalar_cleanup

.L_vector_loop:
    # Load 4 doubles (unaligned)
    vmovupd (%rsi), %ymm1
    # Multiply by broadcasted scalar
    vmulpd %ymm0, %ymm1, %ymm1
    # Store 4 doubles (unaligned)
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 32 bytes (4 * 8)
    addq $32, %rsi
    # Decrement count by 4
    subq $4, %rdi
    # Loop while count > 3
    cmpq $3, %rdi
    ja .L_vector_loop

.L_scalar_cleanup:
    # Handle remaining 0, 1, 2, or 3 elements
    testq %rdi, %rdi
    jz .L_done

    # Element 1
    vmulsd (%rsi), %xmm0, %xmm1
    vmovsd %xmm1, (%rsi)
    decq %rdi
    jz .L_done
    addq $8, %rsi

    # Element 2
    vmulsd (%rsi), %xmm0, %xmm1
    vmovsd %xmm1, (%rsi)
    decq %rdi
    jz .L_done
    addq $8, %rsi

    # Element 3
    vmulsd (%rsi), %xmm0, %xmm1
    vmovsd %xmm1, (%rsi)

.L_done:
    # Clear upper YMM state for SSE compatibility
    vzeroupper
    ret

.size scal, .-scal
