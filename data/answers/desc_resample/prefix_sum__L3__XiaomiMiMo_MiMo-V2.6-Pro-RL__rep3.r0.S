/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * Computes  out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n.
 *
 * System V AMD64:  rdi = n,  rsi = a,  rdx = out
 *
 * Strategy (AVX2, AT&T syntax):
 *   o The vector loop consumes 8 elements (two ymm registers) at a time.
 *   o Inside each 4-element vector a local inclusive prefix sum is built
 *         s = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *     with two "flip" stages (shift-unshift via vpalignr / vpermq + blend):
 *         p = x + [0, x0, 0, x2]           ->  [x0, x0+x1, x2, x2+x3]
 *         s = p + [0, 0, p1, p1]           ->  full local prefix sums
 *   o The running total T (sum of everything before the current block) is
 *     kept broadcast in %ymm5, so the output block is simply s + T and no
 *     scalar extraction is needed in the hot loop: the new totals are the
 *     last lane of s, broadcast again with vpermq (imm = 0xff).
 *   o Any remaining 0..7 elements are finished with scalar addq/movq.
 *
 * Everything is done with 64-bit integer adds (vpaddq/addq), which wraps
 * modulo 2^64 exactly like C signed long arithmetic.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* Split the work: r10 = # of elements for the vector loop (a
         * multiple of 8), rdi = tail count (0..7), r8 = current index.    */
        movq    %rdi, %r10
        andq    $-8, %r10
        subq    %r10, %rdi

        vpxor   %ymm4, %ymm4, %ymm4          /* zero                      */
        vpxor   %ymm5, %ymm5, %ymm5          /* running total T = 0       */

        xorl    %r8d, %r8d                   /* i = 0                     */
        testq   %r10, %r10
        jz      .Ltail

        .p2align 4
.Lloop:
        /* ---- load a[i .. i+7] ---- */
        vmovdqu (%rsi,%r8,8),   %ymm0        /* a[i .. i+3]               */
        vmovdqu 32(%rsi,%r8,8), %ymm1        /* a[i+4 .. i+7]             */

        /* ---- stage 1: add each element to the one below it in its
                128-bit half:  [x0, x0+x1, x2, x2+x3]                       */
        vpalignr $8, %ymm4, %ymm0, %ymm2     /* [0, x0, 0, x2]            */
        vpalignr $8, %ymm4, %ymm1, %ymm3
        vpaddq   %ymm2, %ymm0, %ymm0
        vpaddq   %ymm3, %ymm1, %ymm1

        /* ---- stage 2: add (x0+x1) to the upper 128-bit half:
                s = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]                     */
        vpermq   $0x55, %ymm0, %ymm2         /* [p1, p1, p1, p1]          */
        vpermq   $0x55, %ymm1, %ymm3
        vpblendq $0x03, %ymm4, %ymm2, %ymm2  /* [0, 0, p1, p1]            */
        vpblendq $0x03, %ymm4, %ymm3, %ymm3
        vpaddq   %ymm2, %ymm0, %ymm0         /* s0 = prefix of a[i..i+3]  */
        vpaddq   %ymm3, %ymm1, %ymm1         /* s1 = prefix of a[i+4..i+7]*/

        /* ---- combine with the running total and propagate the carry ---- */
        vpermq   $0xff, %ymm0, %ymm2         /* S0 broadcast              */
        vpermq   $0xff, %ymm1, %ymm3         /* S1 broadcast              */
        vpaddq   %ymm2, %ymm5, %ymm6         /* T1 = T0 + S0              */
        vpaddq   %ymm2, %ymm3, %ymm2         /* S0 + S1 broadcast         */
        vpaddq   %ymm5, %ymm0, %ymm0         /* out[i..i+3]   = s0 + T0   */
        vpaddq   %ymm6, %ymm1, %ymm1         /* out[i+4..i+7] = s1 + T1   */
        vpaddq   %ymm2, %ymm5, %ymm5         /* T2 = T0 + S0 + S1         */

        vmovdqu  %ymm0, (%rdx,%r8,8)
        vmovdqu  %ymm1, 32(%rdx,%r8,8)

        addq     $8, %r8
        cmpq     %r10, %r8
        jb       .Lloop

.Ltail:
        /* rdi elements left starting at index r8, running total in %ymm5[0] */
        testl   %edi, %edi
        jz      .Ldone
        vmovq   %xmm5, %r9                   /* r9 = T                    */
.Ltail_loop:
        addq    (%rsi,%r8,8), %r9
        movq    %r9, (%rdx,%r8,8)
        incq    %r8
        decq    %rdi
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
