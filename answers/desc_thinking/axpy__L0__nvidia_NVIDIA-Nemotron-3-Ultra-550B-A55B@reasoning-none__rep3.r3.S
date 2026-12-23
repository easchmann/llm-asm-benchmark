    .text
    .globl axpy
    .type axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *   rdx = y
 */
axpy:
    /* Broadcast scalar 'a' (in xmm0) to all lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0

    /* Check if n >= 4 to enter vectorized loop */
    cmpq        $4, %rdi
    jl          .L_scalar_loop         # If n < 4, jump to scalar cleanup

.L_vector_loop:
    /* Load 4 doubles from x (256-bit) */
    vmovupd     (%rsi), %ymm1
    /* Load 4 doubles from y (256-bit) */
    vmovupd     (%rdx), %ymm2
    /* FMA: ymm1 = a * x + y */
    vfmadd231pd %ymm2, %ymm0, %ymm1
    /* Store 4 doubles to y */
    vmovupd     %ymm1, (%rdx)

    /* Advance pointers by 4 elements (32 bytes) */
    addq        $32, %rsi
    addq        $32, %rdx
    subq        $4, %rdi
    /* Loop while n >= 4 */
    cmpq        $4, %rdi
    jge         .L_vector_loop

    /* Check if any elements remain */
    testq       %rdi, %rdi
    je          .L_done

.L_scalar_loop:
    /* Scalar cleanup for remaining 1-3 elements */
    vmovsd      (%rsi), %xmm1          # Load x[i]
    vmulsd      %xmm0, %xmm1, %xmm1    # Multiply by a
    vaddsd      (%rdx), %xmm1, %xmm1   # Add y[i]
    vmovsd      %xmm1, (%rdx)          # Store to y[i]

    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rdi
    jne         .L_scalar_loop

.L_done:
    vzeroupper                          # Clean upper YMM state for ABI compliance
    ret

    .size axpy, .-axpy
