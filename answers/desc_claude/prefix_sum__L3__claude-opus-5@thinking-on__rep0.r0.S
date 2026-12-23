/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * out[i] = a[0] + a[1] + ... + a[i]
 *
 * Strategy: process 4 longs at a time with AVX2.  Within a 256-bit block the
 * prefix sum is built with two shift+add steps (lane shift by 1 and by 2
 * elements); the running total of all previous blocks is kept broadcast in
 * ymm0 and added to the block.  The block total is extracted independently of
 * the running total so the loop-carried dependency is a single vpaddq.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        testq   %rdi, %rdi
        jle     .Lret                   /* nothing to do for n <= 0          */

        xorl    %ecx, %ecx              /* rcx = index                       */
        xorl    %eax, %eax              /* rax = scalar running total        */

        movq    %rdi, %r8
        andq    $-4, %r8                /* r8 = n rounded down to mult. of 4 */
        jz      .Ltail_init             /* fewer than 4 elements             */

        vpxor   %xmm0, %xmm0, %xmm0     /* ymm0 = broadcast running total    */

        .p2align 4
.Lvec_loop:
        vmovdqu (%rsi,%rcx,8), %ymm1            /* [a0,a1,a2,a3]             */

        vpslldq $8, %ymm1, %ymm2                /* [0,a0, 0,a2] (per lane)   */
        vpaddq  %ymm2, %ymm1, %ymm1             /* [a0,a0+a1, a2,a2+a3]      */

        vpermq  $0x55, %ymm1, %ymm2             /* all lanes = a0+a1         */
        vperm2i128 $0x08, %ymm2, %ymm2, %ymm2   /* [0,0, s,s]                */
        vpaddq  %ymm2, %ymm1, %ymm1             /* in-block prefix sums      */

        vpermq  $0xff, %ymm1, %ymm3             /* broadcast block total     */
        vpaddq  %ymm0, %ymm1, %ymm1             /* + running total           */
        vmovdqu %ymm1, (%rdx,%rcx,8)

        vpaddq  %ymm3, %ymm0, %ymm0             /* running += block total    */

        addq    $4, %rcx
        cmpq    %r8, %rcx
        jb      .Lvec_loop

        vmovq   %xmm0, %rax             /* carry running total to scalar     */
        vzeroupper

.Ltail_init:
        cmpq    %rdi, %rcx
        jae     .Lret

        .p2align 4
.Ltail_loop:
        addq    (%rsi,%rcx,8), %rax
        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Ltail_loop

.Lret:
        ret

        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
