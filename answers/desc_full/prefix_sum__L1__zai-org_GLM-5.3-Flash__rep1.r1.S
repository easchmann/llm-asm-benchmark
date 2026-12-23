/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * Computes out[i] = a[0] + a[1] + ... + a[i] for i = 0..n-1.
 *
 * System V AMD64 ABI:
 *   rdi = n  (>= 1)
 *   rsi = a
 *   rdx = out
 *
 * Strategy:
 *   - Process groups of 4 elements with AVX2 (vpaddq), keeping the running
 *     sum of the previous element broadcast across all lanes so that each
 *     lane i of a chunk accumulates correctly and chunks chain together.
 *   - Handle the remaining 0..3 elements with a scalar loop.
 *
 * Clobbers: rax, rcx, r8, r9, ymm0, ymm1.
 */

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    /* carry register ymm0: broadcast of out[i-1] (starts as all-zero) */
    vpxor   %ymm0, %ymm0, %ymm0

    movq    %rdi, %rcx              /* rcx = number of elements remaining */
    movq    %rsi, %r8               /* r8 = a cursor */
    movq    %rdx, %r9               /* r9 = out cursor */

    cmpq    $4, %rcx
    jl      .Lscalar_loop

.Lvec_loop:
    vmovdqu (%r8), %ymm1            /* load a[i..i+3] */
    vpaddq  %ymm0, %ymm1, %ymm1     /* add running sum (broadcast) to each lane */
    vmovdqu %ymm1, (%r9)            /* store out[i..i+3] */

    addq    $32, %r8
    addq    $32, %r9

    /* carry <- out[i+3] broadcast (lane 3 of ymm1) */
    vpermq  $0xff, %ymm1, %ymm0

    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvec_loop

.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Ldone

    /*
     * Recover the running sum as a scalar.
     * After the vector loop, ymm0 holds out[last processed] broadcast;
     * if no vector iterations ran, ymm0 is zero.
     */
    vmovq   %xmm0, %rax

.Lscalar_rest:
    addq    (%r8), %rax
    movq    %rax, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_rest

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
