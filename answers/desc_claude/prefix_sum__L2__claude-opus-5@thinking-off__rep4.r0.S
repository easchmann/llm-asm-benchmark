/* prefix_sum: out[i] = sum_{j<=i} a[j]
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone                  /* n <= 0: nothing to do */

        xorl    %ecx, %ecx              /* i = 0 */
        xorl    %eax, %eax              /* running = 0 */

        /* Need at least 4 elements for the vector body. */
        cmpq    $4, %rdi
        jb      .Ltail

        movq    %rdi, %r8
        andq    $-4, %r8                /* r8 = n & ~3 = vector element count */

        vpxor   %xmm3, %xmm3, %xmm3     /* broadcast of running sum (starts 0) */

        .p2align 4
.Lvec_loop:
        vmovdqu (%rsi,%rcx,8), %ymm0    /* [a0 a1 a2 a3] */

        /* lane-wise inclusive prefix sum within the 256-bit vector:
         *   step 1: shift by 1 element (8 bytes) within each 128-bit half,
         *           add -> each half holds [x0, x0+x1]
         *   step 2: add the 128-bit low-half total into the high half.
         */
        vpslldq $8, %ymm0, %ymm1        /* [0 a0 | 0 a2] */
        vpaddq  %ymm1, %ymm0, %ymm0     /* [a0, a0+a1 | a2, a2+a3] */

        vextracti128 $0, %ymm0, %xmm1   /* low half: [a0, a0+a1] */
        vpshufd $0xEE, %xmm1, %xmm1     /* [a0+a1, a0+a1] */
        vpxor   %xmm2, %xmm2, %xmm2
        vinserti128 $1, %xmm1, %ymm2, %ymm1  /* [0,0 | a0+a1, a0+a1] */
        vpaddq  %ymm1, %ymm0, %ymm0     /* full 4-element prefix sum */

        /* add in the carry from previous iterations */
        vpaddq  %ymm3, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx,%rcx,8)

        /* new running total = last element, broadcast to all lanes */
        vextracti128 $1, %ymm0, %xmm3   /* [s2, s3] */
        vpshufd $0xEE, %xmm3, %xmm3     /* [s3, s3] */
        vpbroadcastq %xmm3, %ymm3

        addq    $4, %rcx
        cmpq    %r8, %rcx
        jb      .Lvec_loop

        vmovq   %xmm3, %rax             /* running = out[i-1] */
        vzeroupper

        .p2align 4
.Ltail:
        cmpq    %rdi, %rcx
        jae     .Ldone
.Ltail_loop:
        addq    (%rsi,%rcx,8), %rax
        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Ltail_loop

.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum
        .section        .note.GNU-stack,"",@progbits
