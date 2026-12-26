/* popcount: for each i, counts[i] = popcount(a[i]) */
/* System V AMD64 ABI: rdi=n, rsi=a, rdx=counts */

	.section .rodata
	.align 32
mask_5555:
	.quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
mask_3333:
	.quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
mask_0f0f:
	.quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
mask_007f:
	.quad 0x000000000000007f, 0x000000000000007f, 0x000000000000007f, 0x000000000000007f

	.section .text
	.globl popcount
	.type popcount, @function
popcount:
	/* Prologue not needed (leaf function, no local stack use) */
	test	%rdi, %rdi
	jle	.Lend			/* n <= 0 (should not happen per spec) */

	mov	%rdi, %r8		/* r8 = n */
	xor	%ecx, %ecx		/* i = 0 */

	/* Load vector masks once */
	vmovdqa	mask_5555(%rip), %ymm2
	vmovdqa	mask_3333(%rip), %ymm3
	vmovdqa	mask_0f0f(%rip), %ymm4
	vmovdqa	mask_007f(%rip), %ymm5

	/* Count of full 4-element vectors: n & ~3 */
	mov	%r8, %r9
	shr	$2, %r9
	shl	$2, %r9			/* r9 = n rounded down to multiple of 4 */

	/* Main loop: process 4 elements per iteration using AVX2 */
.Lloop4:
	cmp	%r9, %rcx
	jge	.Ltail4			/* if i >= r9, go to scalar tail */

	vmovdqu	(%rsi,%rcx,8), %ymm0	/* load 4 x 64‑bit from a[i] */

	/* ymm0 = x - ((x >> 1) & 0x555...555) */
	vpsrlq	$1, %ymm0, %ymm1
	vpand	%ymm1, %ymm2, %ymm1
	vpsubq	%ymm1, %ymm0, %ymm0

	/* ymm0 = (x & 0x333...333) + ((x >> 2) & 0x333...333) */
	vpsrlq	$2, %ymm0, %ymm1
	vpand	%ymm0, %ymm3, %ymm0
	vpand	%ymm1, %ymm3, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	/* ymm0 = (x + (x >> 4)) & 0x0f0f...0f0f */
	vpsrlq	$4, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vpand	%ymm0, %ymm4, %ymm0

	/* ymm0 = x + (x >> 8) + (x >> 16) + (x >> 32) */
	vpsrlq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vpsrlq	$16, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vpsrlq	$32, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	/* mask to 7 bits (max popcount = 64) */
	vpand	%ymm0, %ymm5, %ymm0

	vmovdqu	%ymm0, (%rdx,%rcx,8)	/* store 4 results to counts[i] */
	add	$4, %rcx
	jmp	.Lloop4

	/* Scalar loop for remaining elements (n % 4) */
.Ltail4:
.Lloop1:
	cmp	%r8, %rcx
	jge	.Lend

	mov	(%rsi,%rcx,8), %rax	/* load a[i] */
	popcnt	%rax, %rax		/* count bits */
	mov	%rax, (%rdx,%rcx,8)	/* store counts[i] */
	inc	%rcx
	jmp	.Lloop1

.Lend:
	vzeroupper			/* avoid AVX→SSE transition penalty */
	ret

	.size popcount, .-popcount
