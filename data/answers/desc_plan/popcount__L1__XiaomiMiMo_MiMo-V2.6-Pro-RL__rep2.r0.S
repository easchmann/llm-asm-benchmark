	.section	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	/* rdi = n, rsi = a, rdx = counts (System V AMD64) */

	movq	%rdi, %rcx
	shrq	$2, %rcx		/* rcx = B = n >> 2   (vector iterations) */
	andq	$3, %rdi
	movq	%rdi, %r8		/* r8  = R = n & 3    (tail iterations)   */

	/* vector constants: ymm5 = 0x55.., ymm6 = 0x33.., ymm7 = 0x0F.., ymm8 = 0 */
	vpxor	%ymm8, %ymm8, %ymm8
	movabs	$0x5555555555555555, %rax
	vpbroadcastq	%rax, %ymm5
	movabs	$0x3333333333333333, %rax
	vpbroadcastq	%rax, %ymm6
	movabs	$0x0f0f0f0f0f0f0f0f, %rax
	vpbroadcastq	%rax, %ymm7

	testq	%rcx, %rcx
	jz	.Ltail

	/* ---------------- main AVX2 loop: 4 elements per iteration ----------- */
.Lvloop:
	vmovdqu	(%rsi), %ymm0		/* load a[i .. i+3] */

	vpsrlq	$1, %ymm0, %ymm1
	vpand	%ymm5, %ymm1, %ymm1
	vpsubq	%ymm1, %ymm0, %ymm1	/* 2-bit group counts */

	vpsrlq	$2, %ymm1, %ymm2
	vpand	%ymm6, %ymm2, %ymm2
	vpand	%ymm6, %ymm1, %ymm3
	vpaddq	%ymm3, %ymm2, %ymm2	/* 4-bit group counts */

	vpsrlq	$4, %ymm2, %ymm3
	vpaddq	%ymm3, %ymm2, %ymm3
	vpand	%ymm7, %ymm3, %ymm3	/* per-byte counts (0..8) */

	vpsadbw	%ymm8, %ymm3, %ymm4	/* sum of 8 bytes per 64-bit lane = popcount */
	vmovdqu	%ymm4, (%rdx)		/* store counts[i .. i+3] */

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lvloop

	/* ---------------- scalar tail: 0..3 remaining elements --------------- */
.Ltail:
	testq	%r8, %r8
	jz	.Ldone

	movabs	$0x5555555555555555, %r10
	movabs	$0x3333333333333333, %r11
	movabs	$0x0f0f0f0f0f0f0f0f, %rdi
	movabs	$0x0101010101010101, %r9

.Ltloop:
	movq	(%rsi), %rax

	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r10, %rcx
	subq	%rcx, %rax		/* 2-bit group counts */

	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r11, %rcx
	andq	%r11, %rax
	addq	%rcx, %rax		/* 4-bit group counts */

	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%rdi, %rax		/* per-byte counts (0..8) */

	imulq	%r9, %rax
	shrq	$56, %rax		/* sum of the 8 bytes = popcount */
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jnz	.Ltloop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount
