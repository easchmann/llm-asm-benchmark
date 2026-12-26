/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * AVX2 implementation: computes an in-register prefix sum of 8 longs per
 * iteration and keeps the running total broadcast in ymm4.  The only
 * loop-carried dependency is a single vpaddq.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	testq	%rdi, %rdi
	jle	.Lret			/* n <= 0: nothing to do */

	vpxor	%xmm4, %xmm4, %xmm4	/* ymm4 = running total (broadcast) = 0 */
	xorl	%ecx, %ecx		/* i = 0 */

	movq	%rdi, %r8
	andq	$-8, %r8		/* r8 = n & ~7  : vectorized element count */
	jz	.Ltail

.Lloop8:
	vmovdqu	(%rsi,%rcx,8), %ymm0	/* A = a[i..i+3] */
	vmovdqu	32(%rsi,%rcx,8), %ymm1	/* B = a[i+4..i+7] */

	/* ---- local prefix sum within A (4 x 64-bit) ---- */
	vpslldq	$8, %ymm0, %ymm2	/* per-128-bit-lane shift */
	vpaddq	%ymm2, %ymm0, %ymm0	/* [a0, a0+a1, a2, a2+a3] */
	vpermq	$0x55, %ymm0, %ymm2	/* broadcast element 1 */
	vperm2i128 $0x08, %ymm2, %ymm2, %ymm2	/* [0, 0, e1, e1] */
	vpaddq	%ymm2, %ymm0, %ymm0	/* full 4-wide prefix of A */

	/* ---- local prefix sum within B ---- */
	vpslldq	$8, %ymm1, %ymm3
	vpaddq	%ymm3, %ymm1, %ymm1
	vpermq	$0x55, %ymm1, %ymm3
	vperm2i128 $0x08, %ymm3, %ymm3, %ymm3
	vpaddq	%ymm3, %ymm1, %ymm1	/* full 4-wide prefix of B */

	/* ---- combine blocks (off the critical path) ---- */
	vpermq	$0xff, %ymm0, %ymm5	/* sA = broadcast(sum of A) */
	vpermq	$0xff, %ymm1, %ymm6	/* sB = broadcast(sum of B) */
	vpaddq	%ymm5, %ymm6, %ymm6	/* s8 = sA + sB */
	vpaddq	%ymm5, %ymm1, %ymm1	/* B += sA */

	/* ---- add running total and store ---- */
	vpaddq	%ymm4, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rcx,8)
	vpaddq	%ymm4, %ymm1, %ymm1
	vmovdqu	%ymm1, 32(%rdx,%rcx,8)

	vpaddq	%ymm6, %ymm4, %ymm4	/* running total += s8 */

	addq	$8, %rcx
	cmpq	%r8, %rcx
	jb	.Lloop8

.Ltail:
	vmovq	%xmm4, %rax		/* scalar running total */
	cmpq	%rdi, %rcx
	jae	.Lend

.Ltail_loop:
	addq	(%rsi,%rcx,8), %rax
	movq	%rax, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Ltail_loop

.Lend:
	vzeroupper
.Lret:
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
