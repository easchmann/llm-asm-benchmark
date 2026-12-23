/*
 * double nrm2(long n, const double *x);
 *
 * System V AMD64 ABI:
 *   rdi = n (number of elements, >= 1)
 *   rsi = x (pointer to n doubles)
 *   return value in xmm0
 *
 * Computes sqrt(sum_i x[i]^2).
 * Main loop is vectorized with AVX (4 doubles per iteration),
 * remaining 1-3 elements are handled with scalar SSE2.
 */
    .text
    .p2align 4
    .globl nrm2
    .type   nrm2, @function
nrm2:
    /* ymm1 = 256-bit accumulator, zero it (also clears upper lanes) */
    vxorpd     %xmm1, %xmm1, %xmm1

    /* main vector loop: need at least 4 elements */
    cmpq       $4, %rdi
    jb         .Ltail

    .p2align 4
.Lloop:
    vmovupd    (%rsi), %ymm0          /* load 4 doubles (alignment agnostic) */
    vmulpd     %ymm0, %ymm0, %ymm0    /* square them */
    vaddpd     %ymm0, %ymm1, %ymm1    /* accumulate: lane j sums x[i]^2, i = j mod 4 */
    addq       $32, %rsi
    subq       $4, %rdi
    cmpq       $4, %rdi
    jae        .Lloop

.Ltail:
    /* handle remaining 0..3 elements with scalar adds */
    testq      %rdi, %rdi
    je         .Lreduce

    .p2align 4
.Ltail_loop:
    movsd      (%rsi), %xmm0
    mulsd      %xmm0, %xmm0
    addsd      %xmm0, %xmm1
    addq       $8, %rsi
    subq       $1, %rdi
    jne        .Ltail_loop

.Lreduce:
    /* horizontal sum of the four lanes in ymm1 */
    vextractf128 $1, %ymm1, %xmm2      /* xmm2 = [p2, p3] */
    vaddpd     %xmm1, %xmm2, %xmm2    /* xmm2 = [p0+p2, p1+p3] */
    movhlps    %xmm2, %xmm3           /* xmm3 = p1+p3 */
    addsd      %xmm3, %xmm2           /* xmm2 = p0+p1+p2+p3 */
    sqrtsd     %xmm2, %xmm0           /* result = sqrt(sum of squares) */
    ret

    .size nrm2, .-nrm2

    /* mark stack as non-executable */
    .section .note.GNU-stack,"",@progbits
