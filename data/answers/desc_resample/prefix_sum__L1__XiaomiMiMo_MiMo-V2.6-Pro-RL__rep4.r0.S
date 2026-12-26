/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * Inclusive prefix sum (running total) of n signed 64-bit values.
 * SysV AMD64 ABI:  %rdi = n, %rsi = a, %rdx = out
 *
 * Strategy
 * --------
 * The serial dependency is unavoidable, but most of the work can be done
 * with AVX2: every group of 4 elements is reduced to an inclusive scan of the
 * 4 lanes of a ymm register (2 shifts + 2 adds), and only a single scalar
 * carry has to be propagated between groups.  The carry is kept "splatted"
 * (broadcast to all four lanes) in %ymm7 so that it can simply be added to
 * the next group's vectors.
 *
 *   ymm1 = (a0,a1,a2,a3)  ->  (a0, a0+a1, a0+a1+a2, a0+a1+a2+a3)
 *   ymm2 = (a4,a5,a6,a7)  ->  same for the second half, then += splat(sum(a0..a3))
 *   both += splat(running sum), stored, and the new running sum is
 *   splat(out[i+7]) obtained with a single vpermq.
 *
 * Any leftover elements at the end (n % 8) are finished in a scalar loop.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

/* ------------------------------------------------------------------
 * PS_BLOCK a b
 *   Process 8 elements: 2 ymm loads at displacements a and b (b = a+32),
 *   write 8 prefix sums to out at the same displacements.
 *   Uses %ymm1,%ymm2,%ymm3 and the running-sum splat %ymm7; %rsi/%rdx
 *   (a/out) are not modified by the macro.
 * ------------------------------------------------------------------ */
.macro  PS_BLOCK a b
        vmovdqu         \a(%rsi), %ymm1         /* a[i+0 .. i+3]          */
        vmovdqu         \b(%rsi), %ymm2         /* a[i+4 .. i+7]          */

        /* inclusive scan of the four lanes of %ymm1 (shift right 8 bytes,
           zero filled in-lane, then shift right 16 bytes across the reg) */
        vpsrldq         $8, %ymm1, %ymm3
        vpaddq          %ymm3, %ymm1, %ymm1
        vperm2i128      $0x08, %ymm1, %ymm1, %ymm3
        vpaddq          %ymm3, %ymm1, %ymm1

        /* inclusive scan of the four lanes of %ymm2 */
        vpsrldq         $8, %ymm2, %ymm3
        vpaddq          %ymm3, %ymm2, %ymm2
        vperm2i128      $0x08, %ymm2, %ymm2, %ymm3
        vpaddq          %ymm3, %ymm2, %ymm2

        /* propagate subtotal of the first 4 into the second 4 */
        vpermq          $0xFF, %ymm1, %ymm3
        vpaddq          %ymm3, %ymm2, %ymm2

        /* add the global running sum */
        vpaddq          %ymm7, %ymm1, %ymm1
        vpaddq          %ymm7, %ymm2, %ymm2

        vmovdqu         %ymm1, \a(%rdx)
        vmovdqu         %ymm2, \b(%rdx)

        /* new running sum = out[i+7] (lane 3 of %ymm2) */
        vpermq          $0xFF, %ymm2, %ymm7
.endm

        .p2align 4
prefix_sum:
        /* %rdi = n, %rsi = a, %rdx = out */
        vpxor           %ymm7, %ymm7, %ymm7     /* running sum splat = 0  */

        movq            %rdi, %r8
        andq            $7, %r8                 /* %r8  = n % 8 (tail)    */
        shrq            $3, %rdi                /* %rdi = n / 8 (blocks)  */

        /* Run (n/8) % 4 single blocks first so that the main loop sees a
           number of blocks that is a multiple of 4.  Correct order is kept,
           the carry in %ymm7 simply flows from one block to the next. */
        movq            %rdi, %rcx
        andq            $3, %rcx
        je              .Lmulti
        .p2align 4
.Lsingle:
        PS_BLOCK 0 32
        addq            $64, %rsi
        addq            $64, %rdx
        subq            $1, %rcx
        jne             .Lsingle

.Lmulti:
        shrq            $2, %rdi                /* 4 blocks per iteration */
        je              .Ltail
        .p2align 4
.Lloop4:
        PS_BLOCK 0 32
        PS_BLOCK 64 96
        PS_BLOCK 128 160
        PS_BLOCK 192 224
        addq            $256, %rsi
        addq            $256, %rdx
        subq            $1, %rdi
        jne             .Lloop4

        /* ---- scalar tail: the remaining n % 8 elements ---- */
.Ltail:
        testq           %r8, %r8
        je              .Ldone
        vmovq           %xmm7, %rax             /* current running sum    */
        .p2align 4
.Ltail_loop:
        addq            (%rsi), %rax
        movq            %rax, (%rdx)
        addq            $8, %rsi
        addq            $8, %rdx
        subq            $1, %r8
        jne             .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
