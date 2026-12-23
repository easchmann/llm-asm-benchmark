.section .text
.balign 16
.globl scal
.type scal, @function
scal:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = a (double)
    # rdx = x (double *)

    # Broadcast scalar 'a' to all elements of YMM0.
    # The scalar argument 'a' is passed in the xmm1 register.
    vbroadcastsd %xmm1, %ymm0

    # If n < 4, skip vector loop entirely.
    cmpq $4, %rdi
    jb .L_scalar_loop

.L_vector_loop:
    # Load 4 doubles (256 bits) from x
    vmovupd (%rdx), %ymm1
    # Multiply by a (in ymm0)
    vmulpd %ymm0, %ymm1, %ymm1
    # Store 4 doubles back to x
    vmovupd %ymm1, (%rdx)
    # Advance pointer by 32 bytes (4 doubles)
    addq $32, %rdx
    # Decrement counter by 4
    subq $4, %rdi
    # Loop if n >= 4
    cmpq $4, %rdi
    jae .L_vector_loop

    # Scalar cleanup for remaining 0-3 elements
.L_scalar_loop:
    testq %rdi, %rdi
    jz .L_exit

.L_scalar_iter:
    # Load scalar double
    vmovsd (%rdx), %xmm1
    # Multiply by a (low 64 bits of ymm0 / xmm0)
    vmulsd %xmm0, %xmm1, %xmm1
    # Store scalar double
    vmovsd %xmm1, (%rdx)
    # Advance pointer by 8 bytes
    addq $8, %rdx
    # Decrement counter
    decq %rdi
    jnz .L_scalar_iter

.L_exit:
    vzeroupper
    ret
.size scal, .-scal
