/*
 * dot(n, x, y)
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = x (const double *)
 *   rdx = y (const double *)
 *   xmm0 = result (double)
 *
 * Uses AVX 256-bit vector instructions.
 */

    .globl dot
    .type  dot, @function

dot:
    /*
     * Register usage:
     *   rdi = n (input)
     *   rsi = x pointer (input)
     *   rdx = y pointer (input)
     *   rcx = index i (vector loop)
     *   rax = n & -4 (vector loop bound)
     *   ymm0 = vector accumulator (4 partial sums)
     *   ymm1 = temporary
     *   xmm0 = final scalar result
     */

    /* rax = n & -4: the largest multiple of 4 <= n */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* Clear the vector accumulator */
    vpxor   %ymm0, %ymm0, %ymm0

    /* Vector loop: process 4 doubles at a time */
    /* rcx = 0, loop while rcx < rax */
    xorq    %rcx, %rcx

    /* If rax is 0, skip to scalar tail */
    cmpq    %rax, %rcx
    jle     1f

.Lvector_loop:
    /* Load x[rcx] .. x[rcx+3] and y[rcx] .. y[rcx+3] */
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  (%rdx, %rcx, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Advance pointers and index */
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

1:
    /*
     * Horizontal reduction of ymm0:
     *   ymm0 = [a0, a1, a2, a3]
     *   Add upper 128 bits to lower 128 bits:
     *     xmm1 = a0 + a2, a1 + a3
     *   Then add the two lanes of xmm1:
     *     xmm0 = a0 + a2 + a1 + a3
     */
    /* ymm1 = ymm0 + reverse-lane-2(ymm0) */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = [a2, a3] */
    vaddpd   %xmm1, %xmm0, %xmm0    /* xmm0 = [a0+a2, a1+a3] */

    /* Now add the two 64-bit lanes of xmm0 */
    /* Shuffle: get [a1+a3, a0+a2] */
    movhlps  %xmm0, %xmm1           /* xmm1 = [a1+a3, a1+a3] */
    addsd    %xmm1, %xmm0           /* xmm0 = a0+a2 + a1+a3 = total */

    /* Scalar tail: process remaining n - (n & -4) elements */
    /* rcx currently holds (n & -4), i.e., the number of elements processed */
    /* We need to process from rcx to n-1 */

    cmpq    %rdi, %rcx
    je      .Ldone

.Lscalar_loop:
    movsd   (%rsi, %rcx, 8), %xmm1
    mulsd   (%rdx, %rcx, 8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size  dot, .-dot
