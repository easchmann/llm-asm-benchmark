/* scal.s - Scale vector x by scalar a: x = a * x
 *
 * void scal(long n, double a, double *x)
 *
 * x has n elements, updated in place. n >= 1.
 * Uses AVX2 for vector loop, AVX scalar for remainder.
 */

.text
.globl scal
.type scal, @function
scal:
    /* Broadcast scalar a (in xmm0) to all four lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Compute number of vector iterations: n / 4 */
    movq    %rdi, %rcx        /* rcx = n */
    shrq    $2, %rcx          /* rcx = n >> 2 (n / 4) */
    testq   %rcx, %rcx
    je      .Lremainder       /* If no full vectors, skip to remainder */

.Lvector_loop:
    /* Load 4 doubles (32 bytes) from x */
    vmovupd (%rsi), %ymm1

    /* Multiply by broadcasted scalar */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store result back to x */
    vmovupd %ymm1, (%rsi)

    /* Advance pointer by 32 bytes (4 doubles) */
    addq    $32, %rsi

    /* Decrement loop counter and continue */
    decq    %rcx
    jne     .Lvector_loop

.Lremainder:
    /* Compute remainder: n % 4 */
    andq    $3, %rdi          /* rdi = n & 3 */
    testq   %rdi, %rdi
    je      .Ldone            /* No remainder, we're done */

    /* Use rcx as remainder counter */
    movq    %rdi, %rcx

.Lscalar_loop:
    /* Load one double (scalar) using AVX instruction */
    vmovsd  (%rsi), %xmm1

    /* Multiply by scalar a (still in xmm0) */
    vmulsd  %xmm0, %xmm1, %xmm1

    /* Store result back */
    vmovsd  %xmm1, (%rsi)

    /* Advance pointer by 8 bytes (1 double) */
    addq    $8, %rsi

    /* Decrement and loop */
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
