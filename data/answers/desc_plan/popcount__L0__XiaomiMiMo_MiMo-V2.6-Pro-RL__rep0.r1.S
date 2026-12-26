/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = popcount(a[i]) for i in [0, n-1], computed with a branchless
 * SIMD/SWAR bit-count (no POPCNT, no AVX, no AVX-512) and a scalar tail.
 * Leaf function: no calls, no stack usage, nothing saved/restored.
 *
 * System V AMD64:  rdi = n, rsi = a, rdx = counts.
 *
 * Strictly SSE2 (baseline of x86-64): 16 bytes = 2 unsigned long per iteration,
 * using vpsadbw's 8-byte sum groups, which are exactly one element wide.
 */

	.text
	.globl	popcount
	.type	popcount, @function
popcount:

	/* materialize the SWAR constants in caller-saved GPRs */
	movabs		$0x5555555555555555, %r8	/* 0x55..  bit-pair mask  */
	movabs		$0x3333333333333333, %r9	/* 0x33..  nibble mask    */
	movabs		$0x0f0f0f0f0f0f0f0f, %r10	/* 0x0f..  byte mask      */
	movabs		$0x0101010101010101, %r11	/* 0x01..  byte-sum mul   */

	/* broadcast each constant over both 64-bit lanes of an xmm register */
	movq		%r8,  %xmm5
	movq		%r9,  %xmm6
	movq		%r10, %xmm7
	punpcklqdq	%xmm5, %xmm5
	punpcklqdq	%xmm6, %xmm6
	punpcklqdq	%xmm7, %xmm7

	pxor		%xmm3, %xmm3			/* zero for psadbw */

	/* main loop: 2 x unsigned long (16 bytes) per iteration */
	cmpq		$2, %rdi
	jb		.Ltail1

	.p2align 4
.Lloop2:
	movdqu		(%rsi), %xmm0			/* a[i], a[i+1] */

	/* x = x - ((x >> 1) & 0x5555..), per 64-bit lane */
	movdqa		%xmm0, %xmm1
	psrlq		$1, %xmm1
	pand		%xmm5, %xmm1
	psubq		%xmm1, %xmm0

	/* x = (x & 0x3333..) + ((x >> 2) & 0x3333..) */
	movdqa		%xmm0, %xmm1
	psrlq		$2, %xmm1
	pand		%xmm6, %xmm1
	pand		%xmm6, %xmm0
	paddq		%xmm1, %xmm0

	/* x = (x + (x >> 4)) & 0x0f0f..  -> every byte holds popcount of that byte */
	movdqa		%xmm0, %xmm1
	psrlq		$4, %xmm1
	paddq		%xmm1, %xmm0
	pand		%xmm7, %xmm0

	/* sum each group of 8 bytes (= each 64-bit element) into a 64-bit field */
	psadbw		%xmm3, %xmm0			/* xmm0 = psadbw(xmm0, xmm3) */

	movdqu		%xmm0, (%rdx)			/* counts[i], counts[i+1] */

	addq		$16, %rsi
	addq		$16, %rdx
	subq		$2, %rdi
	cmpq		$2, %rdi			/* continue while rdi >= 2 */
	jae		.Lloop2

.Ltail1:
	/* at most one scalar element left */
	testq		%rdi, %rdi
	jz		.Ldone

	movq		(%rsi), %rax
	/* branchless SWAR popcount of the 64-bit word */
	movq		%rax, %rcx
	shrq		$1, %rcx
	andq		%r8, %rcx
	subq		%rcx, %rax

	movq		%rax, %rcx
	shrq		$2, %rcx
	andq		%r9, %rcx
	andq		%r9, %rax
	addq		%rcx, %rax

	movq		%rax, %rcx
	shrq		$4, %rcx
	addq		%rcx, %rax
	andq		%r10, %rax

	imulq		%r11, %rax			/* sum the 8 byte counts */
	shrq		$56, %rax

	movq		%rax, (%rdx)

.Ldone:
	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
