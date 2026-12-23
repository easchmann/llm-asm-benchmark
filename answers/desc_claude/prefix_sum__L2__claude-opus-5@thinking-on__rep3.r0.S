/* call-id: 387852 */
/* void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 * Inclusive prefix sum over 64-bit signed integers.
 * Vectorized 4-at-a-time with AVX2 (log-shift Hillis/Steele scan),
 * scalar cleanup for the tail.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        movq    %rdi, %rcx              /* rcx = n                    */
        xorl    %eax, %eax              /* rax = i = 0                */
        xorl    %r9d, %r9d              /* r9  = running scalar sum   */

        movq    %rcx, %r8
        andq    $-4, %r8                /* r8 = n rounded down to 4   */
        testq   %r8, %r8
        jz      .Ltail_check

        vpxor   %xmm3, %xmm3, %xmm3     /* ymm3 = 0 (blend source)    */
        vpxor   %xmm2, %xmm2, %xmm2     /* ymm2 = carry, all lanes 0  */

        .p2align 4
.Lvec_loop:
        vmovdqu (%rsi,%rax,8), %ymm0    /* [x0 x1 x2 x3]              */

        /* shift lanes left by 1 (toward higher index), zero fill */
        vpermq  $0x90, %ymm0, %ymm1     /* [x0 x0 x1 x2]              */
        vpblendd $0x03, %ymm3, %ymm1, %ymm1  /* [0 x0 x1 x2]          */
        vpaddq  %ymm1, %ymm0, %ymm0     /* [x0, x0+x1, x1+x2, x2+x3]  */

        /* shift lanes left by 2, zero fill */
        vpermq  $0x40, %ymm0, %ymm1     /* [y0 y0 y0 y1]              */
        vpblendd $0x0F, %ymm3, %ymm1, %ymm1  /* [0 0 y0 y1]           */
        vpaddq  %ymm1, %ymm0, %ymm0     /* full 4-lane prefix sum     */

        /* add carry from previous blocks */
        vpaddq  %ymm2, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx,%rax,8)

        /* broadcast last lane as the new carry */
        vpermq  $0xFF, %ymm0, %ymm2

        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lvec_loop

        vmovq   %xmm2, %r9              /* carry into scalar register */

.Ltail_check:
        cmpq    %rcx, %rax
        jae     .Ldone

        .p2align 4
.Ltail_loop:
        movq    (%rsi,%rax,8), %r10
        addq    %r10, %r9
        movq    %r9, (%rdx,%rax,8)
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
