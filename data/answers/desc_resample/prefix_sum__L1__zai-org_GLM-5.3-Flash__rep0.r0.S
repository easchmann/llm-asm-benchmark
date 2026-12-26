/* prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64: n = rdi, a = rsi, out = rdx.
 *
 * Strategy:
 *   - Main loop processes 4 elements (one ymm vector) per iteration using a
 *     shift-and-add prefix scan; the running scalar sum is broadcast and
 *     added to every block before storing.
 *   - Remaining (n % 4) elements are handled with a scalar epilogue that
 *     continues the running sum.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        xorl    %r10d, %r10d            /* r10 = s = 0 (running sum)      */
        movq    %rsi, %r8               /* r8 = read pointer (a)          */
        movq    %rdx, %r9               /* r9 = write pointer (out)       */
        vpxor   %ymm3, %ymm3, %ymm3     /* zero vector (for blends)       */

        cmpq    $4, %rdi
        jb      .Lscalar

        /* ---- vector loop: 4 elements per iteration ---- */
.Lvec:
        vmovdqu (%r8), %ymm0            /* v = [a0, a1, a2, a3]           */

        /* shift by one qword: [v0, v0, v1, v2] */
        vpermq  $0x90, %ymm0, %ymm1
        /* zero lane 0 -> [0, v0, v1, v2] */
        vpblendd $0x01, %ymm3, %ymm1, %ymm1
        /* t1 = v + shift1 = [v0, v0+v1, v1+v2, v2+v3] */
        vpaddq  %ymm1, %ymm0, %ymm0

        /* shift by two qwords (need [0,0,t1_0,t1_1]) */
        vperm2i128 $0x02, %ymm0, %ymm0, %ymm2
        /* t2 = t1 + shift2 = inclusive scan of v */
        vpaddq  %ymm2, %ymm0, %ymm0

        /* add running sum s to all lanes */
        vmovq   %r10, %xmm4
        vpbroadcastq %xmm4, %ymm4
        vpaddq  %ymm4, %ymm0, %ymm0

        vmovdqu %ymm0, (%r9)            /* store out[i..i+3]              */

        /* new s = s + (v0+v1+v2+v3) = lane 3 of scan (before carry add) */
        vextracti128 $1, %ymm0, %xmm1
        vpextrq $1, %xmm1, %rax
        addq    %rax, %r10

        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec

        /* ---- scalar epilogue: 0..3 remaining elements ---- */
.Lscalar:
        testq   %rdi, %rdi
        jz      .Ldone
.Lscalar_loop:
        movq    (%r8), %rax
        addq    %rax, %r10              /* s += a[i]                      */
        movq    %r10, (%r9)             /* out[i] = s                     */
        addq    $8, %r8
        addq    $8, %r9
        subq    $1, %rdi
        jne     .Lscalar_loop

.Ldone:
        vzeroupper
        xorl    %eax, %eax
        ret

        .size   prefix_sum, . - prefix_sum
