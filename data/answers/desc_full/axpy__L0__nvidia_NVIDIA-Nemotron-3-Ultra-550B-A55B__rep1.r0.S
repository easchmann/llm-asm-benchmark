.section .text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # If n < 4, skip vector loop
    cmp $3, %rdi
    jbe .L_scalar

.L_vector_loop:
    # Load 4 doubles from x (unaligned)
    vmovupd (%rsi), %ymm1
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Add y
    vaddpd (%rdx), %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 4 * 8 = 32 bytes
    add $32, %rsi
    add $32, %rdx
    # Decrement count by 4
    sub $4, %rdi
    # Continue while n >= 4
    cmp $3, %rdi
    ja .L_vector_loop

.L_scalar:
    # Process remaining 0-3 elements
    test %rdi, %rdi
    jz .L_done

.L_scalar_loop:
    # Load x[i]
    movsd (%rsi), %xmm1
    # Multiply by a (xmm0 still holds original scalar a)
    mulsd %xmm0, %xmm1
    # Add y[i]
    addsd (%rdx), %xmm1
    # Store result
    movsd %xmm1, (%rdx)

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .L_scalar_loop

.L_done:
    ret
.size axpy, .-axpy
