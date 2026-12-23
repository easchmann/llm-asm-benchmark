.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    # Broadcast scalar 'a' to all 4 lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0

    # If n < 4, skip vector loop
    cmpq $3, %rdi
    jle .L_scalar_loop

.L_vector_loop:
    # Load 4 doubles (256 bits) from x
    vmovupd (%rsi), %ymm1
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Store 4 doubles back to x
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 4 * 8 = 32 bytes
    addq $32, %rsi
    # Decrement element count by 4
    subq $4, %rdi
    # Continue while n >= 4
    cmpq $4, %rdi
    jge .L_vector_loop

.L_scalar_loop:
    # Process remaining 0-3 elements using scalar SSE2 instructions
    testq %rdi, %rdi
    jz .L_done

.L_scalar_iter:
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .L_scalar_iter

.L_done:
    ret
.size scal, .-scal
