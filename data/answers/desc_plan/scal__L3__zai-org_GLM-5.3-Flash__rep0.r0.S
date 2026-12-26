/* scal(long n, double a, double *x)
 * System V AMD64: n in %rdi, a in %xmm0, x in %rsi.
 * Vector main loop: AVX, 4 doubles (32 bytes) per iteration.
 * Scalar tail: rest (0..3 elements).
 */
    .text
    .globl scal
    .type scal, @function
scal:
    /* Broadcast a to all four lanes of %ymm0; keep scalar a in %xmm0. */
    vbroadcastsd %xmm0, %ymm0

    /* groups = n >> 2 ; rem = n & 3 */
    movq    %rdi, %rax
    shrq    $2, %rax            /* number of full 4-double groups */
    andq    $3, %rdi            /* remaining element count (0..3) */

    /* Vector main loop: 4 doubles per iteration via unaligned 256-bit ops. */
    testq   %rax, %rax
    je      .Ltail
.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jne     .Lvec_loop

    /* Scalar tail: rem = 0..3 elements, 8 bytes at a time. */
.Ltail:
    testq   %rdi, %rdi
    je      .Ldone
.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
