    .text
    .globl axpy
    .type axpy, @function

axpy:
    /*
     * System V AMD64 calling convention:
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (const double*)
     *   rdx = y (double*)
     *
     * We will use:
     *   %rcx = main loop counter (number of 4-element chunks)
     *   %r8  = remaining element count
     *   %r9  = address offset in bytes
     *   %ymm1 = broadcast of a
     *   %ymm2 = temporary for x loads
     *   %ymm3 = temporary for y loads and result
     */

    /* Broadcast a into all 4 doubles of ymm1 */
    vbroadcastsd %xmm0, %ymm1

    /* Compute number of vector iterations: n / 4 */
    movq    %rdi, %rcx
    shrq    $2, %rcx           /* rcx = n/4 */

    /* Compute remainder: n % 4 */
    movq    %rdi, %r8
    andq    $3, %r8            /* r8 = n mod 4 */

    /* Save original pointers for offset calculations */
    movq    %rsi, %r9
    subq    %rsi, %r9          /* r9 = 0 initially */

    /* Vector loop: process 4 doubles at a time */
    xorl    %r9d, %r9d         /* offset = 0 */
    testq   %rcx, %rcx
    je      .Lscalar_loop      /* if zero, skip vector loop */

.Lvector_loop:
    /* Load 4 doubles from x[offset/8 .. offset/8+3] */
    vmovupd (%rsi,%r9,8), %ymm2

    /* Load 4 doubles from y[offset/8 .. offset/8+3] */
    vmovupd (%rdx,%r9,8), %ymm3

    /* Compute y = a*x + y */
    vfmadd213pd %ymm3, %ymm1, %ymm2   /* ymm2 = a*x + y */

    /* Store result back to y */
    vmovupd %ymm2, (%rdx,%r9,8)

    /* Increment offset by 4 (in elements) */
    addq    $4, %r9

    /* Decrement vector loop counter and loop if needed */
    decq    %rcx
    jne     .Lvector_loop

    /* Handle remaining elements (0-3) */
    testq   %r8, %r8
    je      .Ldone

.Lscalar_loop:
    /* Process remaining elements one at a time */
    leaq    (%rsi,%r9,8), %rsi   /* x + offset */
    leaq    (%rdx,%r9,8), %rdx   /* y + offset */
    movq    %r8, %rcx            /* remaining count */

.Lscalar_iter:
    movsd   (%rsi), %xmm2      /* load x[i] */
    movsd   (%rdx), %xmm3      /* load y[i] */
    mulsd   %xmm0, %xmm2       /* x[i] * a */
    addsd   %xmm2, %xmm3       /* y[i] + x[i]*a */
    movsd   %xmm3, (%rdx)      /* store result */

    addq    $8, %rsi           /* advance x */
    addq    $8, %rdx           /* advance y */
    decq    %rcx
    jne     .Lscalar_iter

.Ldone:
    vzeroupper                 /* clear upper AVX state (optional but safe) */
    ret

.size axpy, .-axpy
