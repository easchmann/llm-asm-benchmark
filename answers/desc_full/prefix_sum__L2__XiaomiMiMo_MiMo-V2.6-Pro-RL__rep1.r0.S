/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64:  rdi = n, rsi = a, rdx = out
 *
 * out[i] = a[0] + a[1] + ... + a[i],   0 <= i < n   (n >= 1)
 * a and out hold n 64-bit signed longs, never overlap, out is write only.
 *
 * Implementation (AVX2):
 *   - the loop consumes 16 longs (128 bytes) per iteration;
 *   - every 4-long ymm vector is turned into its own inclusive prefix sum
 *       t = v + (v << 8 bytes)              -> [a0, a0+a1, a2, a2+a3]
 *       L = t + [0,0,t1,t1]                 -> [a0, a0+a1, a0+a1+a2, a0+..+a3]
 *   - the four per-vector totals are chained into four carries (kept as a
 *     4x64 broadcast in ymm0) which are added to the local prefix vectors
 *     before they are written out;
 *   - the remaining 0..15 elements are finished with a small scalar loop.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        vpxor   %ymm15, %ymm15, %ymm15        /* zero register                  */
        vpxor   %ymm0, %ymm0, %ymm0           /* running total (broadcast) = 0  */

        cmpq    $16, %rdi
        jb      .Ltail

        .p2align 4
.Lblock:
/* ---------------- vector 0 : a[0..3] ---------------- */
        vmovdqu (%rsi), %ymm13
        vpslldq $8, %ymm13, %ymm14            /* [0, a0, 0, a2]                 */
        vpaddq  %ymm14, %ymm13, %ymm14        /* [a0, a0+a1, a2, a2+a3]         */
        vpermq  $0x55, %ymm14, %ymm13         /* t[1] in every lane             */
        vpblendd $0x0f, %ymm15, %ymm13, %ymm13/* [0, 0, t1, t1]                 */
        vpaddq  %ymm14, %ymm13, %ymm1         /* L0 = local inclusive prefix    */
        vpermq  $0xff, %ymm1, %ymm5           /* s0 = total of vector 0         */

/* ---------------- vector 1 : a[4..7] ---------------- */
        vmovdqu 32(%rsi), %ymm13
        vpslldq $8, %ymm13, %ymm14
        vpaddq  %ymm14, %ymm13, %ymm14
        vpermq  $0x55, %ymm14, %ymm13
        vpblendd $0x0f, %ymm15, %ymm13, %ymm13
        vpaddq  %ymm14, %ymm13, %ymm2
        vpermq  $0xff, %ymm2, %ymm6           /* s1                             */

/* ---------------- vector 2 : a[8..11] ---------------- */
        vmovdqu 64(%rsi), %ymm13
        vpslldq $8, %ymm13, %ymm14
        vpaddq  %ymm14, %ymm13, %ymm14
        vpermq  $0x55, %ymm14, %ymm13
        vpblendd $0x0f, %ymm15, %ymm13, %ymm13
        vpaddq  %ymm14, %ymm13, %ymm3
        vpermq  $0xff, %ymm3, %ymm7           /* s2                             */

/* ---------------- vector 3 : a[12..15] ---------------- */
        vmovdqu 96(%rsi), %ymm13
        vpslldq $8, %ymm13, %ymm14
        vpaddq  %ymm14, %ymm13, %ymm14
        vpermq  $0x55, %ymm14, %ymm13
        vpblendd $0x0f, %ymm15, %ymm13, %ymm13
        vpaddq  %ymm14, %ymm13, %ymm4
        vpermq  $0xff, %ymm4, %ymm8           /* s3                             */

/* ---------------- carry chain within the block ---------------- */
        vpaddq  %ymm0, %ymm5, %ymm9           /* c1 = c0 + s0                   */
        vpaddq  %ymm9, %ymm6, %ymm10          /* c2 = c1 + s1                   */
        vpaddq  %ymm10, %ymm7, %ymm11         /* c3 = c2 + s2                   */

/* ---------------- patch carries in and store ---------------- */
        vpaddq  %ymm0, %ymm1, %ymm13
        vmovdqu %ymm13, (%rdx)
        vpaddq  %ymm9, %ymm2, %ymm13
        vmovdqu %ymm13, 32(%rdx)
        vpaddq  %ymm10, %ymm3, %ymm13
        vmovdqu %ymm13, 64(%rdx)
        vpaddq  %ymm11, %ymm4, %ymm13
        vmovdqu %ymm13, 96(%rdx)

        vpaddq  %ymm11, %ymm8, %ymm0          /* carry for the next block       */

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rdi
        cmpq    $16, %rdi
        jae     .Lblock

/* ---------------- scalar tail: 0..15 left ---------------- */
.Ltail:
        vmovq   %xmm0, %rax                   /* running total so far           */
        testq   %rdi, %rdi
        jz      .Ldone
.Ltail_loop:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ltail_loop
.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
