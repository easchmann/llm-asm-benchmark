	.file	"popcount.S"

/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * counts[i] = number of set bits in a[i]   (0 <= i < n)
 *
 * System V AMD64:  n in %rdi, a in %rsi, counts in %rdx
 *
 * 4 elements per iteration with 256-bit AVX2 vectors:
 *   byte-wise popcount via nibble table lookup (vpshufb),
 *   then per-64-bit-lane summation of the 8 bytes with vpsadbw,
 *   which places the sums directly into the four 64-bit slots.
 * The remaining n & 3 elements are handled by a scalar SWAR loop.
 */

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	/* build vector constants */
	vmovdqa	.LNIBTAB(%rip), %ymm0	/* per-nibble popcount table (2 lanes) */
	vmovdqa	.LMUL0F(%rip), %ymm1	/* 0x0F in every byte */
	vpxor	%ymm6, %ymm6, %ymm6	/* zero, used by vpsadbw */

	/* rcx = number of 4-element chunks = n >> 2 */
	movq	%rdi, %rcx
	shrq	$2, %rcx
	jz	.Ltail

	.p2align 4
.Lvloop:
	vmovdqu	(%rsi), %ymm2		/* load 4 unsigned longs */

	vpand	%ymm1, %ymm2, %ymm3	/* low nibble of each byte */
	vpsrlq	$4, %ymm2, %ymm4	/* shift right by 4 bits per 64-bit lane */
	vpand	%ymm1, %ymm4, %ymm4	/* high nibble of each byte (masked) */

	vpshufb	%ymm3, %ymm0, %ymm3	/* popcount of low nibbles  */
	vpshufb	%ymm4, %ymm0, %ymm4	/* popcount of high nibbles */
	vpaddb	%ymm4, %ymm3, %ymm2	/* popcount of every byte (0..8) */

	vpsadbw	%ymm6, %ymm2, %ymm2	/* sum 8 bytes -> one 64-bit slot each */

	vmovdqu	%ymm2, (%rdx)		/* store counts[4i .. 4i+3] */

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$1, %rcx
	jnz	.Lvloop

.Ltail:
	/* tail count = n & 3  (rsi/rdx already point at the first tail element) */
	movq	%rdi, %rax
	andq	$3, %rax
	jz	.Ldone

	/* scalar SWAR constants */
	movabs	$0x5555555555555555, %r8
	movabs	$0x3333333333333333, %r9
	movabs	$0x0F0F0F0F0F0F0F0F, %r10
	movabs	$0x0101010101010101, %r11

	.p2align 4
.Lsloop:
	movq	(%rsi), %rcx			/* w = a[j] */
	movq	%rcx, %rdi
	shrq	$1, %rdi
	andq	%r8, %rdi
	subq	%rdi, %rcx			/* w -= (w >> 1) & 0x55..55 */

	movq	%rcx, %rdi
	shrq	$2, %rdi
	andq	%r9, %rdi
	andq	%r9, %rcx
	addq	%rdi, %rcx			/* w = (w & 0x33..33) + ((w >> 2) & 0x33..33) */

	movq	%rcx, %rdi
	shrq	$4, %rdi
	addq	%rcx, %rdi
	andq	%r10, %rdi			/* w = (w + (w >> 4)) & 0x0F..0F */

	imulq	%r11, %rdi
	shrq	$56, %rdi			/* final byte sum = popcount */

	movq	%rdi, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rax
	jnz	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount


	.section	.rodata
	/* byte PopCount(k) for k = 0..15, once per 128-bit lane (vpshufb) */
	.p2align 5
.LNIBTAB:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

	/* 0x0F in every byte of a ymm register */
	.p2align 5
.LMUL0F:
	.byte	0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
	.byte	0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
	.byte	0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
	.byte	0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F

	.section	.note.GNU-stack,"",@progbits
