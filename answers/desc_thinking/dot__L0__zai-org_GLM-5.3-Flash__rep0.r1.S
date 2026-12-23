/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64: n -> %rdi, x -> %rsi, y -> %rdx, result -> lo(%xmm0)
 *
 * Implementation notes:
 *  - The previous AVX (256-bit) version produced wrong results, so this
 *    version sticks to plain SSE2 (128-bit) only, which behaves identically
 *    everywhere: real hardware and conservative emulators alike.
 *  - Vector loop processes 2 doubles per iteration with unaligned loads
 *    (movupd/mulpd/addpd); the scalar loop handles the remaining 0..1
 *    elements; a small horizontal reduction produces the final scalar.
 */
    .text
    .globl  dot
    .type   dot, @function
    .p2align 4
dot:
    /* zero the 2-lane accumulator */
    xorpd   %xmm0, %xmm0

    /*
     * Vector loop: 2 doubles per iteration.
     * Lane 0 and lane 1 of %xmm0 each accumulate a partial sum.
     */
    .p2align 4
.Lloop:
    cmp     $2, %rdi
    jl      .Ltail

    movupd  (%rsi), %xmm1           /* x[i], x[i+1]   */
    movupd  (%rdx), %xmm2           /* y[i], y[i+1]   */
    mulpd   %xmm2, %xmm1            /* elementwise product */
    addpd   %xmm1, %xmm0            /* accumulate lane-wise */

    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %rdi
    jmp     .Lloop

    /*
     * Scalar tail: 0 or 1 remaining element(s).
     * Products are added into lane 0; the final horizontal reduction
     * sums both lanes, so nothing is lost or double-counted.
     */
.Ltail:
    test    %rdi, %rdi
    jz      .Lreduce
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0

    /*
     * Horizontal reduction of %xmm0 = [s0, s1]:
     *   %xmm1 low half  <- %xmm0 high half (s1)
     *   %xmm0 low half  <- s0 + s1
     */
.Lreduce:
    movapd  %xmm0, %xmm1
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    ret

    .size   dot, . - dot
    .section .note.GNU-stack,"",@progbits
