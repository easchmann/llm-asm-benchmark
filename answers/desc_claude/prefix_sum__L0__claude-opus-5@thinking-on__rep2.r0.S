/* prefix_sum: out[i] = sum(a[0..i]) for i in [0, n)
 *
 *   void prefix_sum(long n, const long *a, long *out)
 *       rdi = n, rsi = a, rdx = out
 *
 * Strategy:
 *   The main loop consumes 8 longs (two ymm registers) per iteration.
 *   Each vector gets an in-register prefix sum (log2(4) = 2 steps:
 *   intra-lane shift+add, then broadcast of the low lane total into the
 *   high lane).  The second vector is offset by the total of the first,
 *   and only then is the loop-carried value ("carry", broadcast to all
 *   lanes) added.  The grand total of the 8 elements is produced off the
 *   critical path, so the loop-carried dependency is a single vpaddq
 *   (1 cycle) per 8 elements.
 *   Leftovers (< 8 elements) are handled by a plain scalar loop.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		/* running sum s = 0 */
	testq	%rdi, %rdi
	jle	.Ldone			/* n <= 0: nothing to do */

	xorl	%r8d, %r8d		/* i = 0 */
	cmpq	$8, %rdi
	jb	.Ltail			/* too short for the vector loop */

	movq	%rdi, %rcx
	andq	$-8, %rcx		/* rcx = n rounded down to multiple of 8 */
	vpxor	%xmm3, %xmm3, %xmm3	/* ymm3 = carry = 0 (all lanes) */

	.p2align 4
.Lloop:
	vmovdqu	(%rsi,%r8,8), %ymm0		/* v0 = a[i..i+3]   */
	vmovdqu	32(%rsi,%r8,8), %ymm1		/* v1 = a[i+4..i+7] */

	/* --- in-register prefix sum of ymm0 --- */
	vpslldq	$8, %ymm0, %ymm2		/* [0,a0 | 0,a2]            */
	vpaddq	%ymm2, %ymm0, %ymm0		/* [a0,a01 | a2,a23]        */
	vpunpckhqdq %ymm0, %ymm0, %ymm2		/* [a01,a01 | a23,a23]      */
	vperm2i128 $0x08, %ymm2, %ymm2, %ymm2	/* [0,0 | a01,a01]          */
	vpaddq	%ymm2, %ymm0, %ymm0		/* p0 = full prefix of v0   */

	/* --- in-register prefix sum of ymm1 --- */
	vpslldq	$8, %ymm1, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1
	vpunpckhqdq %ymm1, %ymm1, %ymm2
	vperm2i128 $0x08, %ymm2, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1		/* p1 = full prefix of v1   */

	/* --- stitch the two halves together --- */
	vpermq	$0xff, %ymm0, %ymm2		/* broadcast total of v0    */
	vpaddq	%ymm2, %ymm1, %ymm1		/* q1 = p1 + total(v0)      */
	vpermq	$0xff, %ymm1, %ymm4		/* grand total of 8 elems   */

	/* --- apply the loop-carried value and store --- */
	vpaddq	%ymm3, %ymm0, %ymm5
	vpaddq	%ymm3, %ymm1, %ymm6
	vpaddq	%ymm4, %ymm3, %ymm3		/* carry += grand total     */

	vmovdqu	%ymm5, (%rdx,%r8,8)
	vmovdqu	%ymm6, 32(%rdx,%r8,8)

	addq	$8, %r8
	cmpq	%rcx, %r8
	jb	.Lloop

	vmovq	%xmm3, %rax			/* s = carry (all lanes equal) */
	vzeroupper

	.p2align 4
.Ltail:
	cmpq	%rdi, %r8
	jae	.Ldone
	addq	(%rsi,%r8,8), %rax
	movq	%rax, (%rdx,%r8,8)
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Ltail

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
