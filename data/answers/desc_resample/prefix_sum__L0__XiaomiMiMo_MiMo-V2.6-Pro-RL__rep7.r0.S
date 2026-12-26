/* --------------------------------------------------------------------------
 *  void prefix_sum(long n, const long *a, long *out);
 *
 *      out[i] = a[0] + a[1] + ... + a[i]      for 0 <= i < n
 *
 *  System V AMD64:  n -> %rdi,  a -> %rsi,  out -> %rdx
 *  All adds are 64-bit wraps (same as the scalar reference for non-overflowing
 *  inputs).
 *
 *  Implementation: an AVX2 vector loop processes 16 elements (four 4xint64
 *  vectors) per iteration; the leading n mod 16 elements are done with a plain
 *  scalar loop.
 *
 *  Intra-vector prefix sum of x = [x0 x1 x2 x3]:
 *      t = x + slli_si256(x, 8)          -> [x0, x0+x1, x2, x2+x3]
 *      p = t + permute2x128(t, 0x08)     -> [x0, x0+x1, x0+x1+x2, sum(x)]
 *  p[3] is the total of the vector; it is broadcast with vpermq 0xff and added
 *  to the following vector, chaining four vectors into one prefix run over 16
 *  elements.  The running scalar sum is kept broadcast in %ymm8 and added to
 *  the four output vectors; the new running sum is the high lane of the last
 *  output vector, broadcast again with vpermq 0xff.  Hence the loop-carried
 *  dependency is only vpaddq + vpermq per 16 elements.
 * -------------------------------------------------------------------------- */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        /* ---- scalar prologue: first (n mod 16) elements --------------- */
        movq    %rdi, %rcx
        andq    $15, %rcx               /* rcx = n % 16                      */
        xorl    %eax, %eax              /* running sum s = 0                 */
        testq   %rcx, %rcx
        je      .Lscalar_done
.Lscalar:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Lscalar
.Lscalar_done:

        /* ---- count of elements left (multiple of 16) ------------------ */
        movq    %rdi, %rcx
        andq    $-16, %rcx
        je      .Ldone

        vmovq   %rax, %xmm8
        vpbroadcastq %xmm8, %ymm8       /* ymm8 = s in every lane            */
        xorl    %r9d, %r9d              /* index into the remaining part     */

        .p2align 4
.Lloop:
        /* ---- 4 vectors of 4 int64 = 16 elements ---------------------- */
        vmovdqu  0(%rsi,%r9,8), %ymm0
        vmovdqu 32(%rsi,%r9,8), %ymm1
        vmovdqu 64(%rsi,%r9,8), %ymm2
        vmovdqu 96(%rsi,%r9,8), %ymm3

        /* block 0: p0 = local prefix sum of ymm0 */
        vpslldq     $8, %ymm0, %ymm4
        vpaddq      %ymm4, %ymm0, %ymm0
        vperm2i128  $0x08, %ymm0, %ymm0, %ymm4   /* [, , t0, t1]            */
        vpaddq      %ymm4, %ymm0, %ymm0          /* p0                      */

        /* block 1: p1 = local prefix sum of ymm1 */
        vpslldq     $8, %ymm1, %ymm5
        vpaddq      %ymm5, %ymm1, %ymm1
        vperm2i128  $0x08, %ymm1, %ymm1, %ymm5
        vpaddq      %ymm5, %ymm1, %ymm1          /* p1                      */

        /* carry the total of block 0 into block 1 */
        vpermq      $0xFF, %ymm0, %ymm5          /* broadcast total(block0) */
        vpaddq      %ymm5, %ymm1, %ymm1          /* q1 = p1 + total0        */

        /* block 2 */
        vpslldq     $8, %ymm2, %ymm6
        vpaddq      %ymm6, %ymm2, %ymm2
        vperm2i128  $0x08, %ymm2, %ymm2, %ymm6
        vpaddq      %ymm6, %ymm2, %ymm2          /* p2                      */
        vpermq      $0xFF, %ymm1, %ymm6          /* broadcast total0+total1 */
        vpaddq      %ymm6, %ymm2, %ymm2          /* q2                      */

        /* block 3 */
        vpslldq     $8, %ymm3, %ymm7
        vpaddq      %ymm7, %ymm3, %ymm3
        vperm2i128  $0x08, %ymm3, %ymm3, %ymm7
        vpaddq      %ymm7, %ymm3, %ymm3          /* p3                      */
        vpermq      $0xFF, %ymm2, %ymm7          /* broadcast total0..2     */
        vpaddq      %ymm7, %ymm3, %ymm3          /* q3                      */

        /* ---- outputs: add the running scalar to each of the four ------ */
        vpaddq      %ymm8, %ymm0, %ymm4
        vpaddq      %ymm8, %ymm1, %ymm5
        vpaddq      %ymm8, %ymm2, %ymm6
        vpaddq      %ymm8, %ymm3, %ymm7

        vmovdqu     %ymm4,  0(%rdx,%r9,8)
        vmovdqu     %ymm5, 32(%rdx,%r9,8)
        vmovdqu     %ymm6, 64(%rdx,%r9,8)
        vmovdqu     %ymm7, 96(%rdx,%r9,8)

        /* new running sum = high lane of the last output vector */
        vpermq      $0xFF, %ymm7, %ymm8

        addq        $16, %r9
        cmpq        %rcx, %r9
        jb          .Lloop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
