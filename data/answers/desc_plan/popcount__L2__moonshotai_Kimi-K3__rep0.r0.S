/* ---------------------------------------------------------------------
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n        (>= 1, kept unchanged; final loop bound)
 *   rsi = a        (input,  n unsigned longs)
 *   rdx = counts   (output, n longs; does not overlap a)
 *
 * counts[i] = number of set bits in a[i].
 *
 * Main loop: 4 elements (32 bytes) per iteration with AVX2 using the
 * pshufb nibble-LUT + psadbw byte-popcount algorithm.
 * Remainder: 0..3 elements with scalar SWAR popcount.
 * ------------------------------------------------------------------ */
	.text
	.p2align	4
	.globl	popcount
	.type	popcount, @function
popcount:
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* rcx = n & -4  (vector-loop bound, n4) */
	xorl	%eax, %eax		/* rax = i = 0 */
	testq	%rcx, %rcx
	je	.Lrem_check		/* n < 4: skip the whole vector path */

	/* One-time vector constant setup. */
	vmovdqa	mask_0F(%rip), %ymm1	/* 0x0F in every byte (nibble mask) */
	vmovdqa	lut_nib(%rip), %ymm2	/* per-nibble popcount LUT, both lanes */
	vpxor	%ymm3, %ymm3, %ymm3	/* zero for vpsadbw */

	.p2align	4
.Lvec_loop:
	vmovdqu	(%rsi,%rax,8), %ymm0	/* ymm0 = a[i..i+3] */

	vpand	%ymm1, %ymm0, %ymm4	/* low nibble of each byte */
	vpshufb	%ymm4, %ymm2, %ymm4	/* its popcount (LUT stays in ymm2) */

	vpsrlw	$4, %ymm0, %ymm5
	vpand	%ymm1, %ymm5, %ymm5	/* high nibble of each byte */
	vpshufb	%ymm5, %ymm2, %ymm5	/* its popcount */

	vpaddb	%ymm5, %ymm4, %ymm6	/* per-byte popcounts (0..8) */
	vpsadbw	%ymm6, %ymm3, %ymm6	/* sum each 8 bytes -> one qword per elem */

	vmovdqu	%ymm6, (%rdx,%rax,8)	/* counts[i..i+3] = 0..64 */

	addq	$4, %rax
	cmpq	%rcx, %rax
	jl	.Lvec_loop

	/* Scalar remainder: i in [n4, n), i.e. 0..3 SWAR iterations. */
.Lrem_check:
	cmpq	%rdi, %rax
	jge	.Ldone			/* n was a multiple of 4 */
	.p2align	4
.Lrem_loop:
	movq	(%rsi,%rax,8), %r8	/* x = a[i] */

	movabsq	$0x5555555555555555, %r10
	movq	%r8, %r9
	shrq	$1, %r9
	andq	%r10, %r9
	subq	%r9, %r8		/* x -= (x>>1) & 0x55... */

	movabsq	$0x3333333333333333, %r10
	movq	%r8, %r9
	andq	%r10, %r8
	shrq	$2, %r9
	andq	%r10, %r9
	addq	%r9, %r8		/* x = (x & 0x33..) + ((x>>2) & 0x33..) */

	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	andq	%r10, %r8		/* x = (x + (x>>4)) & 0x0F.. */

	movabsq	$0x0101010101010101, %r10
	imulq	%r10, %r8
	shrq	$56, %r8		/* x >> 56, top byte = byte-sum = popcount */

	movq	%r8, (%rdx,%rax,8)	/* counts[i] = 0..64 */

	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lrem_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

/* ------------------------------------------------------------------ */
	.section	.rodata
	.p2align	5
mask_0F:
	.quad	0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F
lut_nib:					/* popcount of values 0..15 */
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

	.section	.note.GNU-stack,"",@progbits
