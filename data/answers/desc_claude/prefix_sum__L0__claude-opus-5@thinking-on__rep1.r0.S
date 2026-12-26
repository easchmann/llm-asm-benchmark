/* prefix_sum: out[i] = sum(a[0..i]) for i in [0,n)
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * Strategy: AVX2 in-register inclusive prefix sum over blocks of 4 longs
 * (shift-by-1-element + shift-by-2-elements), with a broadcast running
 * carry.  Two blocks are processed per iteration so that the loop-carried
 * dependency (carry -> vpaddq -> vpermq) is amortized over 8 elements.
 * A scalar loop finishes the final < 4 elements.
 *
 * Registers: ymm2 holds the running total broadcast to all 4 lanes.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum,@function
        .p2align 4
prefix_sum:
        xorl    %eax, %eax              /* i = 0 */
        xorl    %r8d, %r8d              /* scalar running sum s = 0 */

        cmpq    $4, %rdi
        jl      .Ltail                  /* n < 4: pure scalar */

        vpxor   %xmm2, %xmm2, %xmm2     /* carry vector = 0 */

        movq    %rdi, %rcx
        andq    $-8, %rcx               /* elements handled by 8-wide loop */
        cmpq    $8, %rdi
        jb      .Lrem4

        .p2align 4
.Lloop8:
        vmovdqu (%rsi,%rax,8), %ymm0            /* block A: a0 a1 a2 a3 */
        vmovdqu 32(%rsi,%rax,8), %ymm3          /* block B: a4 a5 a6 a7 */

        /* ---- in-block inclusive prefix sum of A ---- */
        vpslldq $8, %ymm0, %ymm1                /* [0,a0 | 0,a2] */
        vpaddq  %ymm1, %ymm0, %ymm0             /* [a0, a0+a1 | a2, a2+a3] */
        vpermq  $0x55, %ymm0, %ymm1             /* broadcast elem1 */
        vperm2i128 $0x08, %ymm1, %ymm1, %ymm1   /* zero low lane */
        vpaddq  %ymm1, %ymm0, %ymm0             /* full prefix of A */

        /* ---- in-block inclusive prefix sum of B ---- */
        vpslldq $8, %ymm3, %ymm4
        vpaddq  %ymm4, %ymm3, %ymm3
        vpermq  $0x55, %ymm3, %ymm4
        vperm2i128 $0x08, %ymm4, %ymm4, %ymm4
        vpaddq  %ymm4, %ymm3, %ymm3             /* full prefix of B */

        /* ---- propagate A's total into B ---- */
        vpermq  $0xff, %ymm0, %ymm5             /* broadcast total(A) */
        vpaddq  %ymm5, %ymm3, %ymm3

        /* ---- add running carry, store ---- */
        vpaddq  %ymm2, %ymm0, %ymm0
        vpaddq  %ymm2, %ymm3, %ymm3
        vmovdqu %ymm0, (%rdx,%rax,8)
        vmovdqu %ymm3, 32(%rdx,%rax,8)

        vpermq  $0xff, %ymm3, %ymm2             /* new carry = total so far */

        addq    $8, %rax
        cmpq    %rcx, %rax
        jb      .Lloop8

.Lrem4:
        movq    %rdi, %rcx
        andq    $-4, %rcx               /* elements handled 4-wide */
        cmpq    %rcx, %rax
        jae     .Lvec_done

        .p2align 4
.Lloop4:
        vmovdqu (%rsi,%rax,8), %ymm0
        vpslldq $8, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpermq  $0x55, %ymm0, %ymm1
        vperm2i128 $0x08, %ymm1, %ymm1, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpaddq  %ymm2, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx,%rax,8)
        vpermq  $0xff, %ymm0, %ymm2
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lloop4

.Lvec_done:
        vmovq   %xmm2, %r8              /* carry -> scalar running sum */
        vzeroupper

.Ltail:
        cmpq    %rdi, %rax
        jae     .Ldone
        .p2align 4
.Ltail_loop:
        addq    (%rsi,%rax,8), %r8
        movq    %r8, (%rdx,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Ltail_loop

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
