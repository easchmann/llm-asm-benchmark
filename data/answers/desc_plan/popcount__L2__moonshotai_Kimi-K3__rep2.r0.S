/* popcount(long n, const unsigned long *a, long *counts)
 *
 *	counts[i] = popcount(a[i])	for 0 <= i < n
 *
 * System V AMD64 ABI:  n = %rdi, a = %rsi, counts = %rdx
 *
 * Main loop: AVX2 nibble-LUT algorithm (4 qwords, i.e. 32 bytes, per
 * iteration).  Tail (n & 3 elements): scalar 64-bit SWAR popcount.
 * Only caller-saved registers are used, so there is no stack frame.
 */

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	/* Vector constants: per-nibble popcount LUT (replicated in both
	   128-bit lanes for lane-local vpshufb), low-nibble mask, zero. */
	vmovdqa	.Llut(%rip), %ymm2
	vmovdqa	.Lmask(%rip), %ymm3
	vpxor	%xmm4, %xmm4, %xmm4

	/* End pointer of the vector region: r8 = a + 32 * (n >> 2) */
	movq	%rdi, %rax
	shrq	$2, %rax		/* number of full 4-element groups */
	shlq	$5, %rax		/* ... times 32 bytes */
	leaq	(%rsi,%rax), %r8
	cmpq	%rsi, %r8
	je	.Ltail			/* n < 4: no full groups */

	.p2align 4
.Lvec_loop:				/* processes a[i..i+3] -> counts[i..i+3] */
	vmovdqu	(%rsi), %ymm0		/* four 64-bit elements */
	vpsrlw	$4, %ymm0, %ymm1	/* high nibbles (after masking) */
	vpand	%ymm3, %ymm0, %ymm0	/* isolate low nibbles */
	vpand	%ymm3, %ymm1, %ymm1	/* isolate high nibbles */
	vpshufb	%ymm0, %ymm2, %ymm0	/* popcount of each low nibble */
	vpshufb	%ymm1, %ymm2, %ymm1	/* popcount of each high nibble */
	vpaddb	%ymm1, %ymm0, %ymm0	/* per-byte popcounts (0..8) */
	vpsadbw	%ymm4, %ymm0, %ymm0	/* per-qword popcounts (0..64) */
	vmovdqu	%ymm0, (%rdx)		/* store four results */
	addq	$32, %rsi
	addq	$32, %rdx
	cmpq	%rsi, %r8
	jne	.Lvec_loop

.Ltail:					/* handle the remaining n & 3 elements */
	movl	%edi, %r8d
	andl	$3, %r8d
	je	.Ldone

	movabsq	$0x5555555555555555, %r10
	movabsq	$0x3333333333333333, %r11
	movabsq	$0x0F0F0F0F0F0F0F0F, %rdi	/* n is dead now */
	movabsq	$0x0101010101010101, %rcx

	.p2align 4
.Ltail_loop:				/* scalar SWAR popcount of one qword */
	movq	(%rsi), %rax
	movq	%rax, %r9
	shrq	$1, %r9
	andq	%r10, %r9
	subq	%r9, %rax		/* x -= (x >> 1) & 0x5555... */
	movq	%rax, %r9
	shrq	$2, %r9
	andq	%r11, %rax
	andq	%r11, %r9
	addq	%r9, %rax		/* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
	movq	%rax, %r9
	shrq	$4, %r9
	addq	%r9, %rax
	andq	%rdi, %rax		/* x = (x + (x >> 4)) & 0x0F0F... */
	imulq	%rcx, %rax
	shrq	$56, %rax		/* x = (x * 0x0101...) >> 56 */
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jne	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
	.p2align 5
.Llut:					/* popcount of values 0..15, both lanes */
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:					/* 0x0F in all 32 bytes */
	.fill	32, 1, 0x0F

	.section .note.GNU-stack,"",@progbits
