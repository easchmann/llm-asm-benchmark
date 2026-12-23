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
 *   - Process groups of 4 elements with AVX2.
 *   - Within each group, first compute the intra-block prefix sums using
 *     two shifted adds (log-style):
 *         s1 = a + shift_down_1_zero(a)          lane j = a[j] + a[j-1]
 *         s2 = s1 + shift_down_2_zero(s1)        lane j = a[0..j] summed
 *     Shifts are done with vpermq followed by vpblendd against a zero
 *     vector to zero the "shifted-in" lanes (vpermq alone only rotates).
 *   - Then add the running carry = out[i-1] broadcast to all lanes, so
 *     consecutive groups chain correctly.
 *   - Handle the remaining 0..3 elements with a scalar loop, recovering
 *     the carry from lane 0 of the carry vector.
 *
 * Clobbers: rax, rcx, r8, r9, ymm0-ymm3.
 */

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    vpxor   %ymm0, %ymm0, %ymm0        /* carry: broadcast of out[i-1], starts zero */
    vpxor   %ymm3, %ymm3, %ymm3        /* dedicated zero vector for blends */

    movq    %rdi, %rcx                 /* rcx = elements remaining */
    movq    %rsi, %r8                  /* r8 = a cursor */
    movq    %rdx, %r9                  /* r9 = out cursor */

    cmpq    $4, %rcx
    jl      .Lscalar_loop

.Lvec_loop:
    vmovdqu (%r8), %ymm1               /* ymm1 = a[i..i+3] */

    /* step 1: s1 = a + [0, a[0], a[1], a[2]] */
    vpermq  $0x94, %ymm1, %ymm2        /* lanes [1..3] <- lanes [0..2] of a */
    vpblendd $0x0F, %ymm3, %ymm2, %ymm2 /* zero lane 0 (dwords 0-3) */
    vpaddq  %ymm2, %ymm1, %ymm1        /* lane j = a[j] + a[j-1] */

    /* step 2: s2 = s1 + [0, 0, s1[0], s1[1]] */
    vpermq  $0x40, %ymm1, %ymm2        /* lanes [2..3] <- lanes [0..1] of s1 */
    vpblendd $0xF0, %ymm3, %ymm2, %ymm2 /* zero lanes 0-1 (dwords 4-7) */
    vpaddq  %ymm2, %ymm1, %ymm1        /* lane j = a[0] + ... + a[j] */

    /* add running carry (out[i-1] broadcast) */
    vpaddq  %ymm0, %ymm1, %ymm1
    vmovdqu %ymm1, (%r9)               /* out[i..i+3] */

    /* carry <- out[i+3] broadcast (lane 3) */
    vpermq  $0xFF, %ymm1, %ymm0

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvec_loop

.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Ldone

    /*
     * Recover the running sum as a scalar.
     * After the vector loop, ymm0 lane 0 holds out[last processed];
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
