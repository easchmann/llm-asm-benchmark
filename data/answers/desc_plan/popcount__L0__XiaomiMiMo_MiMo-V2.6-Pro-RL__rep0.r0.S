/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = popcount(a[i]) for i in [0, n-1],  computed with a branchless
 * SIMD bit-twiddling popcount (no POPCNT, no AVX-512), plus a 128-bit and a
 * scalar tail.  Leaf function: no calls, no stack usage.
 *
 * System V AMD64:  rdi = n, rsi = a, rdx = counts.
 */

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	/* zero register used as the second operand of vpsadbw */
	vpxor		%ymm3, %ymm3, %ymm3

	/* materialize the SWAR constants once (caller-saved GPRs) */
	movabs		$0x5555555555555555, %r8	/* 0x55..  bit-pair mask */
	movabs		$0x3333333333333333, %r9	/* 0x33..  nibble mask   */
	movabs		$0x0f0f0f0f0f0f0f0f, %r10	/* 0x0f..  byte mask     */
	movabs		$0x0101010101010101, %r11	/* 0x01..  byte sum mul  */

	/* broadcast them over 256 bits (low 128 bits are used by the tail) */
	vpbroadcastq	%r8,  %ymm5
	vpbroadcastq	%r9,  %ymm6
	vpbroadcastq	%r10, %ymm7

	/* main loop: 4 x unsigned long per iteration */
	cmpq		$4, %rdi
	jb		.Ltail

	.p2align 4
.Lloop4:
	vmovdqu		(%rsi), %ymm0			/* a[i .. i+3] */

	/* x = x - ((x >> 1) & 0x5555..), per 64-bit lane */
	vpsrlq		$1, %ymm0, %ymm1
	vpand		%ymm5, %ymm1, %ymm1
	vpsubq		%ymm1, %ymm0, %ymm0

	/* x = (x & 0x3333..) + ((x >> 2) & 0x3333..) */
	vpsrlq		$2, %ymm0, %ymm1
	vpand		%ymm6, %ymm1, %ymm1
	vpand		%ymm6, %ymm0, %ymm2
	vpaddq		%ymm1, %ymm2, %ymm0

	/* x = (x + (x >> 4)) & 0x0f0f..  -> each byte = popcount of that byte */
	vpsrlq		$4, %ymm0, %ymm1
	vpaddq		%ymm1, %ymm0, %ymm0
	vpand		%ymm7, %ymm0, %ymm0

	/* sum each group of 8 bytes (= each 64-bit element) into a 64-bit field */
	vpsadbw		%ymm3, %ymm0, %ymm0		/* ymm0 = psadbw(ymm0, ymm3) */

	vmovdqu		%ymm0, (%rdx)			/* counts[i .. i+3] */

	addq		$32, %rsi
	addq		$32, %rdx
	subq		$4, %rdi
	cmpq		$4, %rdi			/* continue while rdi >= 4 */
	jae		.Lloop4

.Ltail:
	/* 2 elements via 128-bit VEX ops, only when >= 2 remain */
	cmpq		$2, %rdi
	jb		.Ltail1

	vmovdqu		(%rsi), %xmm0

	vpsrlq		$1, %xmm0, %xmm1
	vpand		%xmm5, %xmm1, %xmm1
	vpsubq		%xmm1, %xmm0, %xmm0

	vpsrlq		$2, %xmm0, %xmm1
	vpand		%xmm6, %xmm1, %xmm1
	vpand		%xmm6, %xmm0, %xmm2
	vpaddq		%xmm1, %xmm2, %xmm0

	vpsrlq		$4, %xmm0, %xmm1
	vpaddq		%xmm1, %xmm0, %xmm0
	vpand		%xmm7, %xmm0, %xmm0

	vpsadbw		%xmm3, %xmm0, %xmm0		/* xmm0 = psadbw(xmm0, xmm3) */
	vmovdqu		%xmm0, (%rdx)

	addq		$16, %rsi
	addq		$16, %rdx
	subq		$2, %rdi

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
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
