.section .text
.globl axpy
.type axpy, @function
axpy:
    # RDI = n, XMM0 = a, RSI = x, RDX = y
    # Broadcast scalar a to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop counter = n / 4
    mov %rdi, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz remainder_loop

vector_loop:
    # Load 4 y values (unaligned)
    vmovupd (%rdx), %ymm1
    # FMA: ymm1 = ymm0 * x + ymm1
    vfmadd231pd (%rsi), %ymm0, %ymm1
    # Store 4 results
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 32 bytes (4 doubles)
    add $32, %rsi
    add $32, %rdx

    dec %rcx
    jnz vector_loop

remainder_loop:
    # Remainder counter = n % 4 (original n still in RDI)
    mov %rdi, %r8
    and $3, %r8
    test %r8, %r8
    jz done

scalar_loop:
    # Load x[i]
    movsd (%rsi), %xmm1
    # Multiply by a
    mulsd %xmm0, %xmm1
    # Add y[i]
    addsd (%rdx), %xmm1
    # Store result
    movsd %xmm1, (%rdx)

    # Advance pointers by 8 bytes (1 double)
    add $8, %rsi
    add $8, %rdx

    dec %r8
    jnz scalar_loop

done:
    ret

.size axpy, .-axpy
