/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   out[i] = a[0] + a[1] + ... + a[i]      for 0 <= i < n
 *
 * x86-64 System V ABI (Linux, GNU assembler, AT&T syntax):
 *   n   -> %rdi
 *   a   -> %rsi
 *   out -> %rdx
 *
 * Strategy: 4 results are produced per iteration with AVX2.
 *
 * For a block x = [x0 x1 x2 x3] the block-local prefix sums
 *
 *      y = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *
 * are built with one 128-bit-lane byte shift + add (which gives
 * [x0, x0+x1, x2, x2+x3]) followed by a cross-lane fix-up that adds
 * (x0+x1) to the upper two lanes.  A running accumulator, kept as a
 * four-way broadcast in %ymm0, is then added.
 *
 * The accumulator is updated from the *local* block total (y[3]), so the
 * only loop-carried dependency is a single vpaddq (1 cycle) and not a
 * permute+add chain.
 *
 * Any leftover elements (n % 4) are finished with a small scalar loop that
 * reuses the accumulated total.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        movq    %rdi, %r8               /* r8 = n                          */
        movq    %rdi, %rcx              /* rcx = n                         */
        andl    $3, %r8d                /* r8 = n % 4, scalar tail length  */
        shrq    $2, %rcx                /* rcx = n / 4, number of blocks   */

        vpxor   %ymm0, %ymm0, %ymm0     /* running total, broadcast        */
        xorl    %eax, %eax              /* scalar running total (0)        */

        testq   %rcx, %rcx
        jz      .Lps_tail               /* n < 4: nothing to vectorize     */

        vmovdqu .Lps_mask(%rip), %ymm4  /* mask [0, 0, -1, -1]             */

        .p2align 4
.Lps_vector_loop:
        vmovdqu (%rsi), %ymm1           /* ymm1 = [x0 x1 x2 x3]            */
        vpslldq $8, %ymm1, %ymm2        /* [0 x0 0 x2]                     */
        vpaddq  %ymm2, %ymm1, %ymm1     /* t = [x0, s1, x2, s3],
                                           s1 = x0+x1, s3 = x2+x3          */
        vpermq  $0x55, %ymm1, %ymm3     /* broadcast s1                    */
        vpand   %ymm4, %ymm3, %ymm3     /* [0, 0, s1, s1]                  */
        vpaddq  %ymm3, %ymm1, %ymm1     /* y = block-local prefix sums,
                                           y[3] = block total              */
        vpaddq  %ymm0, %ymm1, %ymm2     /* out = y + running total         */
        vmovdqu %ymm2, (%rdx)           /* store 4 results                 */
        vpermq  $0xff, %ymm1, %ymm3     /* broadcast the block total       */
        vpaddq  %ymm3, %ymm0, %ymm0     /* running total += block total    */
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lps_vector_loop

        vmovq   %xmm0, %rax             /* running total -> scalar reg     */

.Lps_tail:
        testl   %r8d, %r8d
        jz      .Lps_done
.Lps_tail_loop:
        addq    (%rsi), %rax            /* acc += a[i]                     */
        movq    %rax, (%rdx)            /* out[i] = acc                    */
        addq    $8, %rsi
        addq    $8, %rdx
        decl    %r8d
        jnz     .Lps_tail_loop

.Lps_done:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .align  32
.Lps_mask:
        .quad   0x0000000000000000
        .quad   0x0000000000000000
        .quad   0xffffffffffffffff
        .quad   0xffffffffffffffff
