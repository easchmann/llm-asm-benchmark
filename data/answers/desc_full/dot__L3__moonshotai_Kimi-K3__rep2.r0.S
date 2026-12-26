/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = x, rdx = y
 *   return value in xmm0
 *
 * Processes 4 doubles per iteration with AVX (256-bit), then handles
 * the remaining 0-3 elements with scalar SSE. Uses only unaligned
 * loads, so no alignment assumptions are made.
 */
    .text
    .globl  dot
    .type   dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = {0,0,0,0} */

    movq    %rdi, %rcx
    shrq    $2, %rcx                /* rcx = n / 4 */
    jz      .Lhsum                  /* fewer than 4 elements */

.Lloop4:
    vmovupd (%rsi), %ymm1           /* load x[i..i+3] */
    vmulpd  (%rdx), %ymm1, %ymm1    /* multiply by y[i..i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop4

.Lhsum:
    /* horizontal sum of ymm0 into scalar xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* low + high halves */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* final scalar sum in xmm0 */

    /* handle tail: n % 4 elements */
    andq    $3, %rdi
    jz      .Ldone
.Ltail:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail

.Ldone:
    vzeroupper                      /* clean AVX state before returning */
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
