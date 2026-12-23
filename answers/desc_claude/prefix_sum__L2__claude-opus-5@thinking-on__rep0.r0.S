/* prefix_sum: inclusive prefix sum of long array
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 * call-id: 807006
 */
        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .align  16
prefix_sum:
        testq   %rdi, %rdi
        jle     .Lret                   /* n <= 0: nothing to do */

        xorl    %eax, %eax              /* running scalar sum = 0        */
        xorl    %r8d, %r8d              /* element index i = 0           */

        cmpq    $8, %rdi
        jl      .Ltail                  /* too small for the vector loop */

        /* ---- vectorized main loop: 8 elements per iteration ---- */
        vpxor   %xmm3, %xmm3, %xmm3     /* ymm3 = 0 (blend source)       */
        vpxor   %xmm4, %xmm4, %xmm4     /* ymm4 = carry, broadcast       */

        movq    %rdi, %rcx
        andq    $-8, %rcx               /* rcx = n rounded down to 8     */

        .align  16
.Lvecloop:
        vmovdqu (%rsi,%r8,8), %ymm0     /* a[i+0 .. i+3]                 */
        vmovdqu 32(%rsi,%r8,8), %ymm1   /* a[i+4 .. i+7]                 */

        /* in-register inclusive prefix sum of ymm0 */
        vpermq  $0x93, %ymm0, %ymm2     /* [x3,x0,x1,x2]                 */
        vpblendd $0x03, %ymm3, %ymm2, %ymm2  /* [0 ,x0,x1,x2]            */
        vpaddq  %ymm2, %ymm0, %ymm0     /* [x0,x0+x1,x1+x2,x2+x3]        */
        vperm2i128 $0x08, %ymm0, %ymm0, %ymm2 /* [0,0,p0,p1]             */
        vpaddq  %ymm2, %ymm0, %ymm0     /* full prefix of low block      */

        /* in-register inclusive prefix sum of ymm1 */
        vpermq  $0x93, %ymm1, %ymm2
        vpblendd $0x03, %ymm3, %ymm2, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1
        vperm2i128 $0x08, %ymm1, %ymm1, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1     /* full prefix of high block     */

        /* propagate total of low block into high block */
        vpermq  $0xff, %ymm0, %ymm5     /* broadcast last of low prefix  */
        vpaddq  %ymm5, %ymm1, %ymm1

        /* total of this 8-element block (off the carry critical path) */
        vpermq  $0xff, %ymm1, %ymm6

        /* apply incoming carry and store */
        vpaddq  %ymm4, %ymm0, %ymm0
        vpaddq  %ymm4, %ymm1, %ymm1
        vmovdqu %ymm0, (%rdx,%r8,8)
        vmovdqu %ymm1, 32(%rdx,%r8,8)

        /* carry += block total */
        vpaddq  %ymm6, %ymm4, %ymm4

        addq    $8, %r8
        cmpq    %rcx, %r8
        jb      .Lvecloop

        vmovq   %xmm4, %rax             /* running sum for the tail      */
        vzeroupper

        cmpq    %rdi, %r8
        jae     .Lret

        /* ---- scalar tail (and whole array when n < 8) ---- */
.Ltail:
        .align  16
.Ltailloop:
        addq    (%rsi,%r8,8), %rax
        movq    %rax, (%rdx,%r8,8)
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Ltailloop

.Lret:
        ret
        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
