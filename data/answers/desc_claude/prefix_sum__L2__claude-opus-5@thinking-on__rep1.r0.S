/* call-id: 540978 */
/* void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * Inclusive prefix sum over 64-bit signed integers.
 * Vectorized 4 elements at a time with AVX2, scalar tail.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax			/* i = 0 */
	vpxor	%xmm2, %xmm2, %xmm2		/* ymm2 = running total, broadcast */
	vpxor	%xmm3, %xmm3, %xmm3		/* ymm3 = zero (constant) */

	movq	%rdi, %rcx
	andq	$-4, %rcx			/* rcx = n & ~3 : vector trip count */
	jz	.Ltail

	.p2align 4
.Lloop:
	vmovdqu	(%rsi,%rax,8), %ymm0		/* [a0, a1, a2, a3] (per block) */

	/* in-lane shift by one element and add:
	   -> [a0, a0+a1, a2, a2+a3] */
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	/* broadcast element 1 (a0+a1), keep only in the high lane, add:
	   -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */
	vpermq	$0x55, %ymm0, %ymm1
	vpblendd $0xf0, %ymm1, %ymm3, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	/* add the running total carried in from previous blocks */
	vpaddq	%ymm2, %ymm0, %ymm0

	vmovdqu	%ymm0, (%rdx,%rax,8)

	/* new running total = last element, broadcast to all lanes */
	vpermq	$0xff, %ymm0, %ymm2

	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop

.Ltail:
	cmpq	%rdi, %rax
	jae	.Ldone
	vmovq	%xmm2, %r8			/* scalar running total */
	.p2align 4
.Ltailloop:
	addq	(%rsi,%rax,8), %r8
	movq	%r8, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltailloop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
