.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    # Broadcast scalar 'a' to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Calculate number of 4-element vectors (n / 4)
    mov %rdi, %rcx
    shr $2, %rcx
    jz .L_scalar_cleanup

.L_vector_loop:
    # Load 4 doubles (32 bytes) from x
    vmovupd (%rsi), %ymm0
    # Multiply by broadcasted 'a'
    vmulpd %ymm1, %ymm0, %ymm0
    # Store 4 doubles back to x
    vmovupd %ymm0, (%rsi)

    # Advance pointer by 32 bytes (4 * 8)
    add $32, %rsi
    # Decrement vector count
    dec %rcx
    jnz .L_vector_loop

.L_scalar_cleanup:
    # Handle remaining 0, 1, 2, or 3 elements (n % 4)
    and $3, %rdi
    test %rdi, %rdi
    jz .L_done

    # xmm1 (low lane of ymm1) still holds 'a'
.L_scalar_loop:
    # Load single double
    vmovsd (%rsi), %xmm0
    # Multiply by 'a' (in xmm1)
    vmulsd %xmm1, %xmm0, %xmm0
    # Store single double
    vmovsd %xmm0, (%rsi)

    # Advance pointer by 8 bytes
    add $8, %rsi
    # Decrement count
    dec %rdi
    jnz .L_scalar_loop

.L_done:
    # Clean up upper YMM state for ABI compatibility
    vzeroupper
    ret

.size scal, .-scal
