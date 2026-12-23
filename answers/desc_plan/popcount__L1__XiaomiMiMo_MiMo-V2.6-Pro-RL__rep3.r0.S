/* popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] <- number of 1 bits in a[i],  0 <= i < n.
 *
 * System V AMD64 calling convention:
 *   %rdi = n,  %rsi = a,  %rdx = counts
 * Uses AVX2 in the main loop (4 elements / 32 bytes per iteration) and a
 * scalar SWAR popcount for the remaining n % 4 elements.  Exactly 8*n bytes
 * are read from a and written to counts; no memory outside those ranges is
 * touched, and no other function is called.
 */

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	movq	%rdi, %rcx
	shrq	$2, %rcx		/* rcx = n / 4  (vector iterations) */
	andq	$3, %rdi		/* rdi = n % 4  (scalar tail iterations) */

	/* constants for the vector part */
	vpxor	%ymm4, %ymm4, %ymm4	/* zero, operand of vpsadbw */
	vmovdqu	.Lmask55(%rip), %ymm5
	vmovdqu	.Lmask33(%rip), %ymm6
	vmovdqu	.Lmask0f(%rip), %ymm7

	testq	%rcx, %rcx
	je	.Ltail

	.p2align 4
.Lloop:
	vmovdqu	(%rsi), %ymm0		/* 4 x unsigned long from a */

	/* x = x - ((x >>> 1) & 0x55)  (per byte, word shifts + masks) */
	vpsrlw	$1, %ymm0, %ymm1
	vpand	%ymm5, %ymm1, %ymm1
	vpsubb	%ymm1, %ymm0, %ymm1

	/* x = (x & 0x33) + ((x >>> 2) & 0x33) */
	vpand	%ymm6, %ymm1, %ymm3
	vpsrlw	$2, %ymm1, %ymm2
	vpand	%ymm6, %ymm2, %ymm2
	vpaddb	%ymm2, %ymm3, %ymm3

	/* x = (x + (x >>> 4)) & 0x0F  -> each byte holds its popcount */
	vpsrlw	$4, %ymm3, %ymm2
	vpaddb	%ymm2, %ymm3, %ymm3
	vpand	%ymm7, %ymm3, %ymm3

	/* sum the 8 bytes of every 64-bit lane into that lane */
	vpsadbw	%ymm4, %ymm3, %ymm2
	vmovdqu	%ymm2, (%rdx)		/* 4 x long to counts */

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lloop

	/* remaining n % 4 elements, scalar, 8 bytes each */
.Ltail:
	testq	%rdi, %rdi
	je	.Ldone
	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0F0F0F0F0F0F0F0F, %r11
	movabsq	$0x0101010101010101, %rcx

	.p2align 4
.Ltail_loop:
	movq	(%rsi), %rax

	movq	%rax, %r8
	shrq	$1, %r8
	andq	%r9, %r8
	subq	%r8, %rax

	movq	%rax, %r8
	shrq	$2, %r8
	andq	%r10, %r8
	andq	%r10, %rax
	addq	%r8, %rax

	movq	%rax, %r8
	shrq	$4, %r8
	addq	%r8, %rax
	andq	%r11, %rax

	imulq	%rcx, %rax		/* t * 0x0101...01 */
	shrq	$56, %rax		/* sum of the 8 nibbles */
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
	.p2align 5
.Lmask55:
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
.Lmask33:
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
.Lmask0f:
	.quad	0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F

	.section .note.GNU-stack,"",@progbits
