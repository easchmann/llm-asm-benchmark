/* double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  y -> %rdx
 * Return value in %xmm0.
 *
 * Strategy:
 *   - main loop  : AVX2, 8 doubles per iteration (2 independent 4-wide chains)
 *   - second loop: AVX,  4 doubles per iteration
 *   - tail loop  : SSE2 scalar, 1 double per iteration
 *   - horizontal reduction of the vector accumulator, plus the scalar tail sum
 * No callee-saved registers are touched, so no prologue/epilogue is needed.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        /* zero the two 4-wide vector accumulators */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1

        movq    %rdi, %rcx              /* rcx = remaining element count */
        cmpq    $8, %rcx
        jb      .Lvec4

        /* ---------------------------------------------------------- */
        /* main vector loop: 8 elements (2 x 4 doubles) per iteration   */
        /* ---------------------------------------------------------- */
.Lmain:
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmovupd (%rdx), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lmain

        /* ---------------------------------------------------------- */
        /* 4-element vector chunk                                     */
        /* ---------------------------------------------------------- */
.Lvec4:
        cmpq    $4, %rcx
        jb      .Lscalar
        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx

        /* ---------------------------------------------------------- */
        /* scalar tail: 0..3 remaining elements (n >= 1 guaranteed)    */
        /* ---------------------------------------------------------- */
.Lscalar:
        vpxor   %xmm2, %xmm2, %xmm2     /* scalar accumulator = 0.0 */
        testq   %rcx, %rcx
        jz      .Lreduce
.Ltail:
        vmovsd  (%rsi), %xmm3
        vmulsd  (%rdx), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx
        jnz     .Ltail

        /* ---------------------------------------------------------- */
        /* horizontal reduction of ymm0/ymm1 + scalar tail sum         */
        /* ---------------------------------------------------------- */
.Lreduce:
        vaddpd          %ymm1, %ymm0, %ymm0     /* 8 partials -> 4 */
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0     /* 4 -> 2          */
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0     /* 2 -> 1          */
        vaddsd          %xmm2, %xmm0, %xmm0     /* + tail sum      */

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
