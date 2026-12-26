	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* sorted */
	movq	%rcx, %r14		/* keys */
	movq	%r8,  %r15		/* idx */
	movq	%rdx, %rbx		/* q */
	xorl	%ebp, %ebp		/* t = 0 */

	/* YMM11 = 0, YMM12 = -1 in every 32-bit element. */
	vpxor	%ymm11, %ymm11, %ymm11
	vpcmpeqd %ymm12, %ymm12, %ymm12

.Lvector_check:
	movq	%rbx, %rax
	subq	%rbp, %rax
	cmpq	$4, %rax
	jl	.Lscalar_check

	/* Load four keys and initialize lo = 0, len = n. */
	vmovdqu	(%r14,%rbp,8), %ymm0
	vpxor	%ymm1, %ymm1, %ymm1
	vmovq	%r12, %xmm2
	vpbroadcastq %xmm2, %ymm2

.Lvector_search:
	/* active = (len > 0), using signed 64-bit comparisons. */
	vpcmpgtq %ymm11, %ymm2, %ymm3
	vptest	%ymm3, %ymm3
	jz	.Lvector_store

	/* half = len >> 1; mid = lo + half. */
	vpsrlq	$1, %ymm2, %ymm4
	vpaddq	%ymm4, %ymm1, %ymm5

	/*
	 * Gather sorted[mid] only for active lanes.  The gather consumes
	 * its mask, so retain the original active mask in YMM3.
	 */
	vpxor	%ymm6, %ymm6, %ymm6
	vmovdqa	%ymm3, %ymm7
	vpgatherqq %ymm7, (%r13,%ymm5,8), %ymm6

	/* right = active && (key > sorted[mid]), signed comparison. */
	vpcmpgtq %ymm6, %ymm0, %ymm7
	vpand	%ymm3, %ymm7, %ymm7

	/* Candidate right-branch state: lo = mid + 1. */
	vpsubq	%ymm12, %ymm5, %ymm5

	/* Candidate right-branch len = len - half - 1. */
	vpsubq	%ymm4, %ymm2, %ymm8
	vpaddq	%ymm12, %ymm8, %ymm8

	/* lo = right ? mid + 1 : old_lo, via a mask blend. */
	vpxor	%ymm1, %ymm5, %ymm9
	vpand	%ymm7, %ymm9, %ymm9
	vpxor	%ymm9, %ymm1, %ymm1

	/* len = right ? len-half-1 : half. */
	vpxor	%ymm4, %ymm8, %ymm10
	vpand	%ymm7, %ymm10, %ymm10
	vpxor	%ymm10, %ymm4, %ymm2

	jmp	.Lvector_search

.Lvector_store:
	vmovdqu	%ymm1, (%r15,%rbp,8)
	addq	$4, %rbp
	jmp	.Lvector_check

.Lscalar_check:
	cmpq	%rbx, %rbp
	jge	.Ldone

	movq	(%r14,%rbp,8), %rdi	/* key */
	xorl	%eax, %eax		/* lo = 0 */
	movq	%r12, %rcx		/* len = n */

.Lscalar_search:
	testq	%rcx, %rcx
	jz	.Lscalar_store

	movq	%rcx, %rdx
	shrq	$1, %rdx		/* half */
	leaq	(%rax,%rdx), %rsi	/* mid = lo + half */

	movq	(%r13,%rsi,8), %r8
	cmpq	%r8, %rdi
	jg	.Lscalar_right		/* key > sorted[mid] */

	/* sorted[mid] >= key: keep lo and search the left portion. */
	movq	%rdx, %rcx
	jmp	.Lscalar_search

.Lscalar_right:
	leaq	1(%rsi), %rax		/* lo = mid + 1 */
	subq	%rdx, %rcx
	decq	%rcx			/* len = len - half - 1 */
	jmp	.Lscalar_search

.Lscalar_store:
	movq	%rax, (%r15,%rbp,8)
	incq	%rbp
	jmp	.Lscalar_check

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
