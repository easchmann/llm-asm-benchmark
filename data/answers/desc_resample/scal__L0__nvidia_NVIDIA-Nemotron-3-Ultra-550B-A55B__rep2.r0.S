.section .text
.globl scal
.type scal, @function
scal:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # If n < 4, skip vector loop
    cmpq $4, %rdi
    jl .L_cleanup

.L_vector_loop:
    # Load 4 doubles (32 bytes) from x
    vmovupd (%rsi), %ymm1
    # Multiply by broadcasted 'a'
    vmulpd %ymm0, %ymm1, %ymm1
    # Store 4 doubles back to x
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 4 elements (32 bytes)
    addq $32, %rsi
    # Decrement count by 4
    subq $4, %rdi
    # Continue while at least 4 elements remain
    cmpq $4, %rdi
    jge .L_vector_loop

.L_cleanup:
    # Handle remaining 0-3 elements
    testq %rdi, %rdi
    jz .L_done

    # Element 1
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    decq %rdi
    jz .L_done
    addq $8, %rsi

    # Element 2
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    decq %rdi
    jz .L_done
    addq $8, %rsi

    # Element 3
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)

.L_done:
    ret
.size scal, .-scal
