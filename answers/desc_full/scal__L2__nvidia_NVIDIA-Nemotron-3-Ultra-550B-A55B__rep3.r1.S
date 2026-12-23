.text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Broadcast scalar 'a' from xmm0 to all 4 lanes of ymm0 (AVX2)
    # AT&T syntax: vbroadcastsd src, dest
    vbroadcastsd %xmm0, %ymm0

    # Check if n < 4
    cmp $3, %rdi
    jbe .L_scalar_cleanup

.L_vector_loop:
    # Load 4 doubles (unaligned)
    vmovupd (%rsi), %ymm1
    # Multiply by broadcasted scalar: ymm1 = ymm0 * ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    # Store 4 doubles (unaligned)
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 32 bytes (4 * 8)
    add $32, %rsi
    # Decrement count by 4
    sub $4, %rdi
    # Continue while count >= 4
    cmp $3, %rdi
    ja .L_vector_loop

.L_scalar_cleanup:
    # Handle remaining 0, 1, 2, or 3 elements
    test %rdi, %rdi
    jz .L_done

    # xmm0 holds 'a' in low 64 bits (from vbroadcastsd)
.L_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add $8, %rsi
    dec %rdi
    jnz .L_scalar_loop

.L_done:
    # Clean upper YMM state for SSE/AVX transition
    vzeroupper
    ret

.size scal, .-scal
