/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * SysV AMD64: rdi = n, rsi = a, rdx = counts
 *
 * Algorithm (AVX2):
 *   For each byte b of a 64-bit element:
 *       pop(b) = table[b & 0x0F] + table[(b >> 4) & 0x0F]     (VPSHUFB)
 *   The 8 byte popcounts are summed into a single 64-bit lane with
 *   VPSADBW versus zero, which leaves exactly the element's popcount
 *   (0..64) in the low 16 bits of each quadword -> a plain 256-bit
 *   store writes counts[i..i+3] directly.
 *
 * Scalar tail (n mod 4 elements) uses SWAR popcount in GPRs.
 */

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	vpbroadcastq	.Lmask(%rip), %ymm5	/* 0x0F..., broadcast to 256 bits */
	vbroadcasti128	.Ltab(%rip), %ymm6	/* nibble popcount table, both 128-bit lanes */
	vpxor		%ymm7, %ymm7, %ymm7	/* zero (used by VPSADBW) */

	/* ---- vector loop: 4 elements (32 bytes) per iteration ---- */
	.p2align 4
.Lvec:
	cmpq	$4, %rdi		/* fewer than 4 elements left? */
	jl	.Ltail

	vmovdqu	(%rsi), %ymm0
	vpand	%ymm5, %ymm0, %ymm1		/* low nibbles of every byte */
	vpsrlq	$4, %ymm0, %ymm2
	vpand	%ymm5, %ymm2, %ymm2		/* high nibbles of every byte */
	vpshufb	%ymm1, %ymm6, %ymm1		/* count of low nibbles  (0..4) */
	vpshufb	%ymm2, %ymm6, %ymm2		/* count of high nibbles (0..4) */
	vpaddb	%ymm2, %ymm1, %ymm3		/* per-byte popcounts (0..8) */
	vpsadbw	%ymm7, %ymm3, %ymm4		/* sum of each 8-byte group */
	vmovdqu	%ymm4, (%rdx)			/* counts[i..i+3] */

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	jmp	.Lvec

	/* ---- scalar tail: (n mod 4) elements in rdi ---- */
.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone

	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movabsq	$0x0101010101010101, %r11

	.p2align 4
.LtailLoop:
	movq	(%rsi), %rcx			/* x */
	movq	%rcx, %rax
	shrq	$1, %rax
	andq	%r8, %rax
	subq	%rax, %rcx			/* t = x - ((x >> 1) & 0x55...) */

	movq	%rcx, %rax
	shrq	$2, %rax
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rax, %rcx			/* t = (t & 0x33...) + ((t >> 2) & 0x33...) */

	movq	%rcx, %rax
	shrq	$4, %rax
	addq	%rcx, %rax
	andq	%r10, %rax			/* (t + (t >> 4)) & 0x0F... */

	imulq	%r11, %rax			/* low 64 bits of t * 0x01... */
	shrq	$56, %rax
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.LtailLoop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.align	16
.Ltab:	/* nibble popcount table: table[i] = popcount(i), i = 0..15 */
	.byte	0,1,1,2, 1,2,2,3, 1,2,2,3, 2,3,3,4
	.align	8
.Lmask:
	.quad	0x0F0F0F0F0F0F0F0F

	.section	.note.GNU-stack,"",@progbits
