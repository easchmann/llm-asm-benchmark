/* prefix_sum: inclusive scan over an array of signed 64-bit values.
 *
 *   void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64: %rdi = n, %rsi = a, %rdx = out
 *
 * Main loop (AVX2, 4 longs per iteration):
 *   1. load x = [x0, x1, x2, x3]
 *   2. intra-vector inclusive scan (permute / blend-zero-fill / add)
 *        -> [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *   3. fold lane 3 (= x0+x1+x2+x3, i.e. the freshly consumed elements only)
 *      into the scalar running total
 *   4. add the OLD running total to every lane and store into out.
 * The order in step 3/4 matters: lane 3 of the scan result does NOT contain
 * the old total, so it is added to the total exactly once.  Up to 3 remaining
 * elements (n mod 4) are finished by a scalar loop.
 *
 * Note on blends: AVX2 has no 256-bit VPBLENDQ; VPBLENDD masks are per 32-bit
 * dword, so zeroing qwords 0 and 1 needs mask 0x0F (dwords 0..3) and zeroing
 * qword 0 needs mask 0x03 (dwords 0,1).  Mask bits set to 1 select the zero
 * register %ymm2.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %ecx, %ecx              /* i = 0 */
        xorq    %r8, %r8                /* running total = 0 */
        movq    %rdi, %r9
        andq    $-4, %r9                /* n_vec = n & ~3  (= floor(n/4)*4) */
        vpxor   %ymm2, %ymm2, %ymm2     /* zero constant for zero-fills */

        cmpq    %r9, %rcx
        jae     .L_scal                 /* fewer than 4 elements: tail only */

        .p2align 4
.L_vec:
        vmovdqu (%rsi,%rcx,8), %ymm0    /* ymm0 = [x0, x1, x2, x3] */

        /* ---- intra-vector inclusive scan (carry-in is added afterwards) */

        /* shift the vector up 2 lanes with zero fill */
        vpermq  $0x4e, %ymm0, %ymm1     /* [x2, x3, x0, x1] */
        vpblendd $0x0f, %ymm2, %ymm1, %ymm1   /* -> [0, 0, x0, x1] */
        vpaddq  %ymm1, %ymm0, %ymm0     /* [x0, x1, x0+x2, x1+x3] */

        /* shift up 1 lane with zero fill */
        vpermq  $0x93, %ymm0, %ymm1     /* [q3, q0, q1, q2] */
        vpblendd $0x03, %ymm2, %ymm1, %ymm1   /* -> [0, q0, q1, q2] */
        vpaddq  %ymm1, %ymm0, %ymm0     /* [x0, x0+x1, x0+x1+x2, sum4] */

        /* ---- running total: capture the OLD total, then add sum4 (lane 3
               of the scan result, which does not contain the old total) */
        vmovq   %r8, %xmm3              /* ymm3 = [t, 0, 0, 0]  (old total) */
        vpermq  $0xff, %ymm0, %ymm5     /* all lanes = lane 3 = sum4 */
        vmovq   %xmm5, %rax
        addq    %rax, %r8               /* total = t + x0+x1+x2+x3 */

        /* ---- out[i..i+3] = old total + intra prefix sums */
        vpaddq  %ymm3, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx,%rcx,8)

        addq    $4, %rcx
        cmpq    %r9, %rcx
        jb      .L_vec

        /* ---- tail: the n mod 4 remaining elements */
.L_scal:
        cmpq    %rdi, %rcx
        jae     .L_done

.L_loop:
        movq    (%rsi,%rcx,8), %rax
        addq    %rax, %r8
        movq    %r8, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .L_loop

.L_done:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section  .note.GNU-stack,"",@progbits
