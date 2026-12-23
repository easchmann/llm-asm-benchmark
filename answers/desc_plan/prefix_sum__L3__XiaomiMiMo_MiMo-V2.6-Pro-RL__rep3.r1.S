/* prefix_sum: inclusive scan of an array of signed longs.
 *
 * void prefix_sum(long n, const long *a, long *out);
 *   %rdi = n, %rsi = a, %rdx = out      (System V AMD64)
 *
 * AVX2 main loop processes 4 elements at a time: the running scalar total is
 * folded into lane 0 before an intra-vector Hillis-Steele scan (shift by 2 and
 * by 1 lanes with zero fill), so the stored vector holds the final prefix sums
 * and lane 3 is exactly the new running total.  Leftover elements (n mod 4)
 * are finished by a scalar loop.
 *
 * Note: AVX2 has no VPBLENDQ; VPBLENDD masks are per 32-bit dword, so the
 * qword-granular blends below use 0x0F (qwords 0,1 = dwords 0..3) and
 * 0x03 (qword 0 = dwords 0,1).
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %ecx, %ecx              /* i = 0 */
        xorq    %r8, %r8                /* running total = 0 */
        movq    %rdi, %r9
        andq    $-4, %r9                /* n_vec = n & ~3 */
        vpxor   %ymm2, %ymm2, %ymm2     /* zero constant for zero-fill shifts */

        cmpq    %r9, %rcx
        jae     .L_scal                 /* n < 4: only scalar tail runs */

        .p2align 4
.L_vec:
        vmovdqu (%rsi,%rcx,8), %ymm0    /* x0 x1 x2 x3 */

        /* carry-in: only lane 0 gets the running total, lanes 1..3 stay
           unchanged (VMOVQ from a 64-bit GP register zeroes bits 64-255)  */
        vmovq   %r8, %xmm3
        vpaddq  %ymm3, %ymm0, %ymm0     /* [t+x0, x1, x2, x3] */

        /* shift up by 2 lanes, zero fill: [0, 0, p0, p1] */
        vpermq  $0x4e, %ymm0, %ymm1     /* [p2, p3, p0, p1] */
        vpblendd $0x0f, %ymm2, %ymm1, %ymm1    /* zero qword lanes 0,1 */
        vpaddq  %ymm1, %ymm0, %ymm0

        /* shift up by 1 lane, zero fill: [0, p0, p1, p2] */
        vpermq  $0x93, %ymm0, %ymm1     /* [p3', p0', p1', p2'] */
        vpblendd $0x03, %ymm2, %ymm1, %ymm1    /* zero qword lane 0 */
        vpaddq  %ymm1, %ymm0, %ymm0     /* inclusive prefix sums */

        vmovdqu %ymm0, (%rdx,%rcx,8)    /* out[i..i+3] */

        /* new running total = lane 3 = t + x0+x1+x2+x3 */
        vpermq  $0xff, %ymm0, %ymm5     /* all lanes = lane 3 */
        vmovq   %xmm5, %rax
        addq    %rax, %r8

        addq    $4, %rcx
        cmpq    %r9, %rcx
        jb      .L_vec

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

        .section .note.GNU-stack,"",@progbits
