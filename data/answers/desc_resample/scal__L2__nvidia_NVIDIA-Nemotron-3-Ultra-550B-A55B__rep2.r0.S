.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Broadcast scalar 'a' to all 4 lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0

    # If n < 4, skip vector loop
    cmp $3, %rdi
    jbe .L_remainder

.L_vector_loop:
    # Load 4 doubles (32 bytes) from x
    vmovupd (%rsi), %ymm1
    # Multiply by scalar (broadcast in ymm0)
    vmulpd %ymm0, %ymm1, %ymm1
    # Store 4 doubles back to x
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 32 bytes (4 doubles)
    add $32, %rsi
    # Decrement count by 4
    sub $4, %rdi
    # Loop while n > 0 (signed comparison, n is positive)
    jg .L_vector_loop

.L_remainder:
    # Handle remaining 0-3 elements with scalar SSE2 instructions
    test %rdi, %rdi
    jz .L_end

.L_scalar_loop:
    # Load one double
    vmovsd (%rsi), %xmm1
    # Multiply by scalar (low 64 bits of xmm0)
    vmulsd %xmm0, %xmm1, %xmm1
    # Store one double
    vmovsd %xmm1, (%rsi)

    # Advance pointer by 8 bytes
    add $8, %rsi
    # Decrement count
    dec %rdi
    jnz .L_scalar_loop

.L_end:
    ret
.size scal, .-scal
