.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar multiplier)
    # rsi = x (pointer to array)

    # Check if we have at least 4 elements for vectorized loop
    cmpq    $4, %rdi
    jl      .Lcleanup

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

.Lvec_loop:
    # Load 4 doubles (32 bytes) from memory
    vmovupd (%rsi), %ymm1
    # Multiply packed doubles: ymm1 = ymm0 * ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store 4 doubles back to memory
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 32 bytes (4 doubles)
    addq    $32, %rsi
    # Decrement element count by 4
    subq    $4, %rdi
    # Loop while remaining count >= 4
    cmpq    $4, %rdi
    jge     .Lvec_loop

.Lcleanup:
    # Handle remaining 0-3 elements with scalar operations
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    # Load single double
    vmovsd  (%rsi), %xmm1
    # Multiply scalar double (low 64 bits of xmm0)
    vmulsd  %xmm0, %xmm1, %xmm1
    # Store single double
    vmovsd  %xmm1, (%rsi)

    # Advance pointer by 8 bytes (1 double)
    addq    $8, %rsi
    # Decrement count
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    ret
.size scal, .-scal
