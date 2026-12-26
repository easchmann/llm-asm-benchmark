.section .text
.globl scal
.type scal, @function
.align 16
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    # Broadcast scalar 'a' to all four lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # If n < 4, skip vector loop
    cmp $4, %rdi
    jl .Lremainder

.Lvector_loop:
    # Load 4 doubles (32 bytes) from x
    vmovupd (%rsi), %ymm1
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Store back to x
    vmovupd %ymm1, (%rsi)
    # Advance pointer by 32 bytes (4 doubles)
    add $32, %rsi
    # Decrement n by 4
    sub $4, %rdi
    # Continue while n >= 4
    cmp $4, %rdi
    jge .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements with scalar code
    test %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    # Load one double
    movsd (%rsi), %xmm1
    # Multiply by a (still in low lane of xmm0)
    mulsd %xmm0, %xmm1
    # Store back
    movsd %xmm1, (%rsi)
    # Advance pointer by 8 bytes
    add $8, %rsi
    # Decrement counter
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    # Clean up upper YMM state for SSE compatibility
    vzeroupper
    ret

.size scal, .-scal
