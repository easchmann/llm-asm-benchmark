.text
.globl scal
.type scal, @function
.align 16
scal:
    # void scal(long n, double a, double *x)
    # rdi = n (count)
    # xmm0 = a (scalar)
    # rsi = x (pointer)

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Calculate vector iteration count (n / 4) and remainder (n % 4)
    movq    %rdi, %rcx        # Copy n to rcx
    andq    $3, %rdi          # rdi = n % 4 (remainder count)
    shrq    $2, %rcx          # rcx = n / 4 (vector iteration count)

    # Check if there are any vector iterations
    testq   %rcx, %rcx
    jz      .L_scalar_loop    # If n < 4, skip vector loop

.L_vector_loop:
    # Load 4 doubles (32 bytes) from x
    vmovupd (%rsi), %ymm1
    # Multiply by broadcasted 'a'
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store 4 doubles back to x
    vmovupd %ymm1, (%rsi)

    # Advance pointer by 32 bytes (4 doubles)
    addq    $32, %rsi
    # Decrement vector counter
    decq    %rcx
    jnz     .L_vector_loop

.L_scalar_loop:
    # Process remaining 0-3 elements using scalar SSE2 instructions
    # xmm0 still holds 'a' in the low 64 bits
    testq   %rdi, %rdi
    jz      .L_done

    .align 4
.L_scalar_iter:
    movsd   (%rsi), %xmm1     # Load x[i]
    mulsd   %xmm0, %xmm1      # x[i] *= a
    movsd   %xmm1, (%rsi)     # Store x[i]
    addq    $8, %rsi          # Next element
    decq    %rdi
    jnz     .L_scalar_iter

.L_done:
    # Clear upper halves of YMM registers to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size scal, .-scal
