.text
.globl scal
.type scal, @function
.align 16
scal:
    # void scal(long n, double a, double *x)
    # rdi = n (count)
    # xmm0 = a (scalar)
    # rsi = x (vector pointer)

    # Broadcast scalar 'a' to all 4 lanes of YMM1
    vbroadcastsd %xmm0, %ymm1

    # Check if n < 8 (process 8 elements per unrolled iteration)
    cmp $8, %rdi
    jl .L_check_4

    # Main loop: process 8 doubles (2 YMM registers) per iteration
    .p2align 4
.L_loop_8:
    # Load first 4 doubles
    vmovupd (%rsi), %ymm0
    # Load next 4 doubles
    vmovupd 32(%rsi), %ymm2

    # Multiply by scalar
    vmulpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm1, %ymm2, %ymm2

    # Store results
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm2, 32(%rsi)

    # Advance pointer by 64 bytes (8 doubles)
    add $64, %rsi
    # Decrement count by 8
    sub $8, %rdi
    # Loop while n >= 8
    cmp $8, %rdi
    jge .L_loop_8

.L_check_4:
    # Check if remaining n >= 4
    cmp $4, %rdi
    jl .L_scalar

    # Process 4 doubles (1 YMM register)
    vmovupd (%rsi), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add $32, %rsi
    sub $4, %rdi

.L_scalar:
    # Process remaining 0-3 elements using scalar SSE2 instructions
    # xmm1 (low 64 bits of ymm1) still holds the scalar 'a'
    test %rdi, %rdi
    jz .L_done

    .p2align 2
.L_scalar_loop:
    vmovsd (%rsi), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add $8, %rsi
    dec %rdi
    jnz .L_scalar_loop

.L_done:
    # Clean up upper YMM state for compatibility with legacy SSE code
    vzeroupper
    ret

.size scal, .-scal
