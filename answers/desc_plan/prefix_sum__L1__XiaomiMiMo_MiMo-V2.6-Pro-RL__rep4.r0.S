/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64:  %rdi = n, %rsi = a, %rdx = out
 *
 * Vector blocks of 4 elements (AVX2, 4 x 64-bit lanes) plus a scalar tail
 * of 0..3 elements.  No calls, no stack usage, no callee-saved registers.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .align  16
prefix_sum:
        /* ---- setup ------------------------------------------------ */
        movq    %rdi, %rax
        shrq    $2, %rax              /* k = n >> 2      (vector blocks) */
        movq    %rdi, %r8
        andq    $3, %r8               /* r = n & 3       (tail elements) */
        xorl    %ecx, %ecx            /* i = 0 (element index)            */
        vpxor   %ymm1, %ymm1, %ymm1   /* s broadcast = 0                 */
        vpxor   %ymm4, %ymm4, %ymm4   /* all-zero register for the blend */

        testq   %rax, %rax
        je      .Ltail                /* k == 0  ->  only tail (n = 1..3) */

        /* ---- vector loop: k iterations, 4 elements each ------------ */
        .p2align 4
.Lvector:
        vmovdqu (%rsi,%rcx,8), %ymm0        /* (a0, a1, a2, a3)         */
        vpslldq $8, %ymm0, %ymm2            /* (  0,  a0,   0,  a2)     */
        vpaddq  %ymm2, %ymm0, %ymm0         /* (a0,  c,  a2,  d)
                                             * c = a0+a1, d = a2+a3     */
        vpermq  $0x55, %ymm0, %ymm3         /* (c, c, c, c)             */
        vpblendd $0x0f, %ymm4, %ymm3, %ymm3 /* (0, 0, c, c)  zero lw dwords */
        vpaddq  %ymm3, %ymm0, %ymm0         /* intra-block prefix sums  */
        vpaddq  %ymm1, %ymm0, %ymm0         /* + running total s        */
        vmovdqu %ymm0, (%rdx,%rcx,8)        /* out[i..i+3] = prefix     */
        vpermq  $0xff, %ymm0, %ymm1         /* s <- new running total   */
        addq    $4, %rcx
        subq    $1, %rax
        jne     .Lvector

        /* ---- scalar tail: r = n & 3 elements ---------------------- */
.Ltail:
        vmovq   %xmm1, %r9            /* scalar running total (0 if skipped) */
        testq   %r8, %r8
        je      .Ldone

.Ltail_loop:
        addq    (%rsi,%rcx,8), %r9    /* s += a[i]  */
        movq    %r9, (%rdx,%rcx,8)    /* out[i] = s */
        addq    $1, %rcx
        subq    $1, %r8
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
