/* void scal(long n, double a, double *x)
 *
 * System V AMD64 calling convention:
 *   n    -> %rdi
 *   a    -> %xmm0
 *   x    -> %rsi
 *
 * Multiplies each of the n doubles at x by a, in place.
 * Uses AVX (4 doubles per iteration) with a scalar SSE tail.
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    /* broadcast the scalar multiplier a into all 4 lanes of %ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* %rcx = number of full 4-element blocks (n / 4) */
    movq    %rdi, %rcx
    shrq    $2, %rcx
    je      .Ltail_check

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm1       /* load 4 doubles          */
    vmulpd  %ymm0, %ymm1, %ymm1 /* multiply by a           */
    vmovupd %ymm1, (%rsi)       /* store back in place     */
    addq    $32, %rsi
    decq    %rcx
    jne     .Lloop4

.Ltail_check:
    /* %rdi = remaining elements (n % 4) */
    andq    $3, %rdi
    je      .Ldone

.Ltail:
    vmovsd  (%rsi), %xmm1       /* load 1 double           */
    vmulsd  %xmm0, %xmm1, %xmm1 /* multiply by a           */
    vmovsd  %xmm1, (%rsi)       /* store back in place     */
    addq    $8, %rsi
    decq    %rdi
    jne     .Ltail

.Ldone:
    vzeroupper                  /* clear upper YMM state   */
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
