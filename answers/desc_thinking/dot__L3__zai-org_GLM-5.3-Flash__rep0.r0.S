/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product (sum of x[i]*y[i]) of two arrays of
 * n doubles. n >= 1.
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = x, rdx = y
 *   result returned in xmm0
 *
 * Strategy:
 *   - Main loop processes 4 doubles per iteration using AVX (256-bit)
 *     unaligned loads. Two accumulators would help slightly, but a
 *     single ymm accumulator keeps the tail/merge logic simple and
 *     is correct for any runtime n.
 *   - Remaining 0..3 elements are handled with a scalar SSE2 loop.
 *   - Horizontal reduction of the vector accumulator at the end,
 *     then the scalar tail sum is added.
 *
 * Assemble with: gcc -c dot.S
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* rdi = n, rsi = x, rdx = y */

    mov     rax, rdi
    and     rax, $3                 /* rax = n % 4  (tail count)          */
    mov     rcx, rdi
    sub     rcx, rax                /* rcx = number of elements handled   */
                                    /*        by the vectorized loop      */

    vxorpd  xmm0, xmm0, xmm0        /* vector accumulator (low 128 bits)  */
    vxorpd  xmm3, xmm3, xmm3        /* scalar accumulator for the tail    */

    test    rcx, rcx
    jz      .Ltail_setup

    /*
     * Vector loop: 4 doubles per iteration.
     * Reads may be unaligned, so vmovupd is used.
     */
.Lvec:
    vmovupd ymm1, [rsi]             /* x[i..i+3]   */
    vmovupd ymm2, [rdx]             /* y[i..i+3]   */
    vmulpd  ymm1, ymm1, ymm2        /* x*y         */
    vaddpd  ymm0, ymm0, ymm1        /* acc += x*y  */
    add     rsi, $32
    add     rdx, $32
    sub     rcx, $4
    ja      .Lvec

.Ltail_setup:
    test    rax, rax
    jz      .Lreduce

    /*
     * Scalar tail loop: remaining 1..3 elements.
     */
.Ltail:
    movsd   xmm1, [rsi]             /* x[i]        */
    mulsd   xmm1, [rdx]             /* x[i]*y[i]   */
    addsd   xmm3, xmm1
    add     rsi, $8
    add     rdx, $8
    sub     rax, $1
    jnz     .Ltail

    /*
     * Horizontal reduction of the vector accumulator:
     *   ymm0 = | a0 | a1 | a2 | a3 |   (a2/a3 in the high 128 bits)
     */
.Lreduce:
    vextractf128 xmm1, ymm0, $1     /* xmm1 = | a2 | a3 |                */
    vaddpd   xmm0, xmm0, xmm1       /* xmm0 = | a0+a2 | a1+a3 |          */
    vhaddpd  xmm0, xmm0, xmm0       /* both lanes = a0+a1+a2+a3          */

    vzeroupper                       /* avoid AVX<->SSE transition stalls */

    addsd   xmm0, xmm3              /* add the scalar tail sum           */
    ret

    .size   dot, .-dot
