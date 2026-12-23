/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product (sum of x[i]*y[i]) of two arrays of
 * n doubles. n >= 1.
 *
 * System V AMD64 calling convention:
 *   %rdi = n, %rsi = x, %rdx = y
 *   result returned in %xmm0
 *
 * Strategy:
 *   - Main loop processes 4 doubles per iteration using AVX (256-bit)
 *     unaligned loads.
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
    /* %rdi = n, %rsi = x, %rdx = y */

    mov     %rdi, %rax
    and     $3, %rax                /* %rax = n % 4  (tail count)         */
    mov     %rdi, %rcx
    sub     %rax, %rcx              /* %rcx = number of elements handled  */
                                    /*        by the vectorized loop      */

    vxorpd  %xmm0, %xmm0, %xmm0     /* vector accumulator (low 128 bits)  */
    vxorpd  %xmm3, %xmm3, %xmm3     /* scalar accumulator for the tail    */

    test    %rcx, %rcx
    jz      .Ltail_setup

    /*
     * Vector loop: 4 doubles per iteration.
     * Reads may be unaligned, so vmovupd is used.
     */
.Lvec:
    vmovupd (%rsi), %ymm1           /* x[i..i+3]   */
    vmovupd (%rdx), %ymm2           /* y[i..i+3]   */
    vmulpd  %ymm2, %ymm1, %ymm1     /* x*y         */
    vaddpd  %ymm1, %ymm0, %ymm0     /* acc += x*y  */
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rcx
    ja      .Lvec

.Ltail_setup:
    test    %rax, %rax
    jz      .Lreduce

    /*
     * Scalar tail loop: remaining 1..3 elements.
     */
.Ltail:
    movsd   (%rsi), %xmm1           /* x[i]        */
    mulsd   (%rdx), %xmm1           /* x[i]*y[i]   */
    addsd   %xmm1, %xmm3
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rax
    jnz     .Ltail

    /*
     * Horizontal reduction of the vector accumulator:
     *   %ymm0 = | a0 | a1 | a2 | a3 |   (a2/a3 in the high 128 bits)
     */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* %xmm1 = | a2 | a3 |                */
    vaddpd  %xmm1, %xmm0, %xmm0     /* %xmm0 = | a0+a2 | a1+a3 |          */
    vhaddpd %xmm0, %xmm0, %xmm0     /* both lanes = a0+a1+a2+a3           */

    vzeroupper                      /* avoid AVX<->SSE transition stalls  */

    addsd   %xmm3, %xmm0            /* add the scalar tail sum            */
    ret

    .size   dot, .-dot
