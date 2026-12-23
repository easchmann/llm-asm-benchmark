	.section	.text
	.globl	popcount
	.type	popcount, @function

/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * System V AMD64:  rdi = n, rsi = a, rdx = counts
 *
 * SSE2-only (no AVX/AVX2): 2 elements (16 bytes) per vector iteration,
 * then a branch-free scalar SWAR pass for a possible odd last element.
 * Everything is branch-free inside the loops; only caller-saved registers
 * are used and no stack is touched.
 */

popcount:
	movq	%rdi, %rcx
	shrq	%rcx			/* rcx = n / 2      = vector iterations    */
	andq	$1, %rdi
	movq	%rdi, %r8		/* r8  = n & 1      = tail iterations      */

	/* --- SSE2 constants in xmm5 = 0x55.., xmm6 = 0x33.., xmm7 = 0x0F.. --- */
	movabs	$0x5555555555555555, %rax
	movq	%rax, %xmm5
	punpcklqdq	%xmm5, %xmm5	/* duplicate into both 64-bit lanes */
	movabs	$0x3333333333333333, %rax
	movq	%rax, %xmm6
	punpcklqdq	%xmm6, %xmm6
	movabs	$0x0f0f0f0f0f0f0f0f, %rax
	movq	%rax, %xmm7
	punpcklqdq	%xmm7, %xmm7
	pxor	%xmm8, %xmm8		/* zero, source operand for psadbw */

	testq	%rcx, %rcx
	jz	.Ltail

	/* ---------------- main SSE2 loop: 2 elements per iteration ----------- */
.Lloop:
	movdqu	(%rsi), %xmm0		/* load a[i], a[i+1] */

	movdqa	%xmm0, %xmm1
	psrlq	$1, %xmm1
	pand	%xmm5, %xmm1
	psubq	%xmm1, %xmm0		/* counts per 2-bit group (0..2) */

	movdqa	%xmm0, %xmm1
	psrlq	$2, %xmm1
	pand	%xmm6, %xmm1
	pand	%xmm6, %xmm0
	paddq	%xmm1, %xmm0		/* counts per 4-bit group (0..4) */

	movdqa	%xmm0, %xmm1
	psrlq	$4, %xmm1
	paddq	%xmm1, %xmm0
	pand	%xmm7, %xmm0		/* counts per byte (0..8) */

	psadbw	%xmm8, %xmm0		/* sum of 8 bytes of each 64-bit lane = popcount */
	movdqu	%xmm0, (%rdx)		/* store counts[i], counts[i+1] (0..64) */

	addq	$16, %rsi
	addq	$16, %rdx
	decq	%rcx
	jnz	.Lloop

	/* ---------------- scalar tail: 0 or 1 remaining element -------------- */
.Ltail:
	testq	%r8, %r8
	jz	.Ldone

	movabs	$0x5555555555555555, %r10
	movabs	$0x3333333333333333, %r11
	movabs	$0x0f0f0f0f0f0f0f0f, %rdi
	movabs	$0x0101010101010101, %r9

	movq	(%rsi), %rax

	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r10, %rcx
	subq	%rcx, %rax		/* counts per 2-bit group */

	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r11, %rcx
	andq	%r11, %rax
	addq	%rcx, %rax		/* counts per 4-bit group */

	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%rdi, %rax		/* counts per byte (0..8) */

	imulq	%r9, %rax		/* multiply by 0x0101..01 */
	shrq	$56, %rax		/* highest byte = sum of the 8 bytes = popcount */
	movq	%rax, (%rdx)

.Ldone:
	ret

	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
