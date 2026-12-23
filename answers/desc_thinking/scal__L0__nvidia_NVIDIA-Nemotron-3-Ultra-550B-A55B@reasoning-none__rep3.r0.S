.section .text
.balign 16
.globl scal
.type scal, @function
scal:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = a (double)
    # rdx = x (double *)

    # Broadcast scalar 'a' to all elements of YMM0
    vbroadcastsd %xmm1, %ymm0

    # Check for small n or misaligned pointers to use scalar cleanup efficiently
    # We aim to process 4 doubles (256-bit) per iteration.
    # If n < 4, jump to scalar loop.
    cmpq $3, %rdi
    jbe .L_scalar_loop

    # Check alignment of x (rdx). Aligned to 32 bytes for VMOVAPD.
    # If unaligned, we can still use VMOVUPD, but aligned is faster on some uarchs.
    # We'll use VMOVUPD for simplicity and correctness on all alignments without branching,
    # but we handle the prologue/epilogue for alignment if beneficial.
    # Here we use a standard vector loop with VMOVUPD (unaligned load/store) which is safe for any alignment.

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
    cmpq $3, %rdi
    ja .L_vector_loop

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
