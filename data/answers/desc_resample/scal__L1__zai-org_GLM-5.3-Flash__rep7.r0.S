/*
 * void scal(long n, double a, double *x)
 *
 * Computes x[i] = a * x[i] for i in [0, n-1], in place.
 *
 * System V ABI (Linux):
 *   rdi   = n
 *   xmm0  = a
 *   rsi   = x
 *
 * Strategy:
 *   - Main loop processes 4 doubles per iteration using AVX (256-bit).
 *   - Remaining 0..3 elements are processed with scalar SSE2.
 *   - Unaligned vmovupd accesses, so no alignment assumption on x.
 */

    .text
    .globl  scal
    .type   scal, @function
scal:
    /* Number of vector-loop elements: n & -4 */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* Number of tail elements: n & 3 */
    movq    %rdi, %rdx
    andq    $3, %rdx

    /* Broadcast a into all lanes: ymm0 = [a, a, a, a] */
    vbroadcastsd %xmm0, %ymm0

    /* If fewer than 4 elements, skip the vector loop. */
    testq   %rax, %rax
    jz      .Lscalar

    movq    %rax, %rcx          /* rcx = number of doubles handled by AVX loop */

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    jnz     .Lvec_loop

.Lscalar:
    /* Handle the 0..3 remaining elements one at a time. */
    testq   %rdx, %rdx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
