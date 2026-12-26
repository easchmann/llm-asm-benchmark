    .text
    .globl axpy
    .type axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   rsi = a
 *   rdx = x
 *   rcx = y
 */
axpy:
    /* Broadcast scalar 'a' (in xmm1/rsi) to all lanes of YMM0 */
    vmovsd      %xmm1, %xmm0           # Move scalar a to xmm0
    vbroadcastsd %xmm0, %ymm0          # Broadcast a to 4 lanes of ymm0

    /* Check if n >= 4 to enter vectorized loop */
    cmpq        $3, %rdi
    jl          .L_scalar_loop         # If n < 4, jump to scalar cleanup

.L_vector_loop:
    /* Load 4 doubles from x (256-bit) */
    vmovupd     (%rdx), %ymm1
    /* FMA: ymm2 = a * x + y */
    vfmadd231pd (%rcx), %ymm0, %ymm1
    /* Store 4 doubles to y */
    vmovupd     %ymm1, (%rcx)

    /* Advance pointers by 4 elements (32 bytes) */
    addq        $32, %rdx
    addq        $32, %rcx
    subq        $4, %rdi
    /* Loop while n >= 4 */
    cmpq        $3, %rdi
    jge         .L_vector_loop

    /* Check if any elements remain */
    testq       %rdi, %rdi
    je          .L_done

.L_scalar_loop:
    /* Scalar cleanup for remaining 1-3 elements */
    vmovsd      (%rdx), %xmm1          # Load x[i]
    vmulsd      %xmm0, %xmm1, %xmm1    # Multiply by a
    vaddsd      (%rcx), %xmm1, %xmm1   # Add y[i]
    vmovsd      %xmm1, (%rcx)          # Store to y[i]

    addq        $8, %rdx
    addq        $8, %rcx
    decq        %rdi
    jne         .L_scalar_loop

.L_done:
    vzeroupper                          # Clean upper YMM state for ABI compliance
    ret

    .size axpy, .-axpy
