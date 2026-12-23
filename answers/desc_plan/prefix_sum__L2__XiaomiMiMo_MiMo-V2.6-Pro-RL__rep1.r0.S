/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   out[i] = a[0] + a[1] + ... + a[i]      (0 <= i < n)
 *
 * System V AMD64:  %rdi = n, %rsi = a, %rdx = out
 * Arithmetic is ordinary 64-bit wrap-around (two's complement), so plain
 * add / vpaddq produce exactly the required signed results.
 *
 * Structure (see plan):  AVX2 vector scan (8 elements / iteration) followed
 * by a scalar tail of the remaining 0..7 elements.  The running total is kept
 * inside a YMM register as a broadcast, and the next total is formed as
 *  carry' = carry + (sum of block 1)  with scalar-equivalent vector adds, so
 * the carry chain costs only 2 cycles per 8 elements.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* n -> %rdi, a -> %rsi, out -> %rdx */
        leaq    (%rsi,%rdi,8), %r8          /* end       = a + 8*n      */
        movq    %rdi, %rcx
        andq    $-8, %rcx                   /* q = n & ~7 (multiple of 8)*/
        leaq    (%rsi,%rcx,8), %rcx         /* vec bound = a + 8*q      */
        vpxor   %ymm4, %ymm4, %ymm4         /* running total = 0        */

        cmpq    %rcx, %rsi
        jae     .Ltail                      /* n < 8 -> pure scalar     */

        .p2align 4
.Lvloop:
        vmovdqu     (%rsi), %ymm0           /* block 0: a[i .. i+3]     */
        vmovdqu     32(%rsi), %ymm1         /* block 1: a[i+4 .. i+7]   */

        /* ---- block 0: local prefix sums, P0[3] = sum of block 0 ---- */
        vpslldq     $8, %ymm0, %ymm12       /* [0,a0,0,a2]  (per lane)  */
        vpaddq      %ymm12, %ymm0, %ymm0    /* [a0, a0+a1, a2, a2+a3]   */
        vextracti128 $1, %ymm0, %xmm12      /* high lane = [a2, a2+a3]  */
        vpshufd     $0xEE, %xmm0, %xmm13    /* [s1, s1], s1 = a0+a1     */
        vpaddq      %xmm13, %xmm12, %xmm12  /* carry across the lanes   */
        vinserti128 $1, %xmm12, %ymm0, %ymm0/* P0 = block prefix sums   */

        /* ---- block 1 ---- */
        vpslldq     $8, %ymm1, %ymm12
        vpaddq      %ymm12, %ymm1, %ymm1
        vextracti128 $1, %ymm1, %xmm12
        vpshufd     $0xEE, %xmm1, %xmm13
        vpaddq      %xmm13, %xmm12, %xmm12
        vinserti128 $1, %xmm12, %ymm1, %ymm1/* P1 = block prefix sums   */

        /* ---- add the running total to both blocks ---- */
        vpermq      $0xFF, %ymm0, %ymm6     /* S0 = sum of block 0      */
        vpermq      $0xFF, %ymm1, %ymm7     /* S1 = sum of block 1      */
        vpaddq      %ymm6, %ymm4, %ymm5     /* C1 = c0 + S0             */
        vpaddq      %ymm4, %ymm0, %ymm0     /* out[i .. i+3]            */
        vpaddq      %ymm5, %ymm1, %ymm1     /* out[i+4 .. i+7]          */
        vpaddq      %ymm7, %ymm5, %ymm4     /* next total = C1 + S1     */

        vmovdqu     %ymm0, (%rdx)
        vmovdqu     %ymm1, 32(%rdx)

        addq        $64, %rsi
        addq        $64, %rdx
        cmpq        %rcx, %rsi
        jb          .Lvloop

.Ltail:
        vmovq       %xmm4, %rax             /* scalar carry             */
        cmpq        %r8, %rsi
        jae         .Ldone
        .p2align 4
.Ltloop:                                    /* 0 .. 7 leftover elements */
        addq        (%rsi), %rax
        movq        %rax, (%rdx)
        addq        $8, %rsi
        addq        $8, %rdx
        cmpq        %r8, %rsi
        jb          .Ltloop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
