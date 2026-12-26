.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (count)
    # xmm0 = a (scalar)
    # rsi = x (pointer to array)

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Check if n < 4
    cmpq $4, %rdi
    jl .Lcleanup

.Lvector_loop:
    # Load 4 doubles (256 bits), multiply by ymm0, store back
    vmulpd %ymm0, (%rsi), %ymm1
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 32 bytes (4 * 8)
    addq $32, %rsi

    # Decrement count by 4
    subq $4, %rdi

    # Loop while count >= 4 (unsigned)
    ja .Lvector_loop

.Lcleanup:
    # Handle remaining 0-3 elements
    testq %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    # Multiply scalar (xmm0) by *x, store back
    vmulsd %xmm0, (%rsi), %xmm1
    vmovsd %xmm1, (%rsi)

    addq $8, %rsi
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    # Clear upper YMM state to avoid AVX/SSE transition penalty
    vzeroupper
    ret

.size scal, .-scal
