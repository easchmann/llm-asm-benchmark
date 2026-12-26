/* popcount.s - x86-64 assembly implementation of popcount function.
   GNU assembler, AT&T syntax, System V calling convention.
   Uses AVX2 for the main loop, scalar fallback for the remainder. */

	.text
	.globl popcount
	.type popcount, @function

popcount:
	/* rdi = n, rsi = a, rdx = counts */

	/* Load all vector constants once */
	vmovdqa .Lmask1(%rip), %ymm12   /* 0x5555555555555555 */
	vmovdqa .Lmask2(%rip), %ymm13   /* 0x3333333333333333 */
	vmovdqa .Lmask3(%rip), %ymm14   /* 0x0f0f0f0f0f0f0f0f */
	vmovdqa .Lmask4(%rip), %ymm15   /* 0x00ff00ff00ff00ff */
	vmovdqa .Lmask5(%rip), %ymm11   /* 0x0000ffff0000ffff */
	vmovdqa .Lmask6(%rip), %ymm10   /* 0x00000000ffffffff */

	/* Main loop: process 4 elements (32 bytes) at a time */
	movq	%rdi, %r8              /* r8 = n */
	cmpq	$4, %r8
	jl	.Ltail

.Lloop4:
	/* Load 4 unsigned long values (32 bytes) */
	vmovdqu	(%rsi), %ymm0

	/* Software popcount for each 64-bit lane */

	/* x = v - ((v >> 1) & 0x5555555555555555) */
	vpsrlq	$1, %ymm0, %ymm1
	vpand	%ymm1, %ymm12, %ymm1
	vpsubq	%ymm1, %ymm0, %ymm0

	/* x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333) */
	vpand	%ymm0, %ymm13, %ymm2
	vpsrlq	$2, %ymm0, %ymm3
	vpand	%ymm3, %ymm13, %ymm3
	vpaddq	%ymm2, %ymm3, %ymm0

	/* x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f */
	vpsrlq	$4, %ymm0, %ymm1
	vpaddq	%ymm0, %ymm1, %ymm0
	vpand	%ymm0, %ymm14, %ymm0

	/* Now sum bytes to get the final bit count in the low 32 bits of each lane */

	/* t = (x & 0x00ff00ff00ff00ff) + ((x >> 8) & 0x00ff00ff00ff00ff) */
	vpand	%ymm0, %ymm15, %ymm1
	vpsrlq	$8, %ymm0, %ymm2
	vpand	%ymm2, %ymm15, %ymm2
	vpaddq	%ymm1, %ymm2, %ymm0

	/* t = (x & 0x0000ffff0000ffff) + ((x >> 16) & 0x0000ffff0000ffff) */
	vpand	%ymm0, %ymm11, %ymm1
	vpsrlq	$16, %ymm0, %ymm2
	vpand	%ymm2, %ymm11, %ymm2
	vpaddq	%ymm1, %ymm2, %ymm0

	/* t = (x + (x >> 32)) & 0x00000000ffffffff */
	vpsrlq	$32, %ymm0, %ymm2
	vpaddq	%ymm0, %ymm2, %ymm0
	vpand	%ymm0, %ymm10, %ymm0

	/* Store the 4 results */
	vmovdqu	%ymm0, (%rdx)

	/* Advance pointers and loop counter */
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %r8
	cmpq	$4, %r8
	jge	.Lloop4

	/* Handle remaining 0..3 elements */
	movq	%r8, %rdi
.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone

	/* Scalar loop for remaining elements */
	movq	%rdi, %rcx
.Ltail_loop:
	movq	(%rsi), %rax          /* load element */

	/* Step 1: v = v - ((v >> 1) & 0x5555555555555555) */
	movq	%rax, %r9
	movq	%rax, %r10
	shrq	$1, %r10
	andq	.Lmask1(%rip), %r10
	subq	%r10, %r9

	/* Step 2: v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333) */
	movq	%r9, %r10
	andq	.Lmask2(%rip), %r10
	movq	%r9, %r11
	shrq	$2, %r11
	andq	.Lmask2(%rip), %r11
	addq	%r10, %r11

	/* Step 3: v = (v + (v >> 4)) & 0x0f0f0f0f0f0f0f0f */
	movq	%r11, %r9
	movq	%r11, %r10
	shrq	$4, %r10
	addq	%r10, %r9
	andq	.Lmask3(%rip), %r9

	/* Step 4: v = (v & 0x00ff00ff00ff00ff) + ((v >> 8) & 0x00ff00ff00ff00ff) */
	movq	%r9, %r10
	andq	.Lmask4(%rip), %r10
	movq	%r9, %r11
	shrq	$8, %r11
	andq	.Lmask4(%rip), %r11
	addq	%r10, %r11

	/* Step 5: v = (v & 0x0000ffff0000ffff) + ((v >> 16) & 0x0000ffff0000ffff) */
	movq	%r11, %r10
	andq	.Lmask5(%rip), %r10
	movq	%r11, %r9
	shrq	$16, %r9
	andq	.Lmask5(%rip), %r9
	addq	%r10, %r9

	/* Step 6: v = (v + (v >> 32)) & 0x00000000ffffffff */
	movq	%r9, %r10
	shrq	$32, %r10
	addq	%r10, %r9

	/* Store result */
	movq	%r9, (%rdx)

	/* Advance */
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ltail_loop

.Ldone:
	vzeroupper                    /* Clear upper halves of YMM registers */
	ret

	.section .rodata
	.balign 32
.Lmask1:
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
.Lmask2:
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
.Lmask3:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
.Lmask4:
	.quad	0x00ff00ff00ff00ff
	.quad	0x00ff00ff00ff00ff
	.quad	0x00ff00ff00ff00ff
	.quad	0x00ff00ff00ff00ff
.Lmask5:
	.quad	0x0000ffff0000ffff
	.quad	0x0000ffff0000ffff
	.quad	0x0000ffff0000ffff
	.quad	0x0000ffff0000ffff
.Lmask6:
	.quad	0x00000000ffffffff
	.quad	0x00000000ffffffff
	.quad	0x00000000ffffffff
	.quad	0x00000000ffffffff

	.size	popcount, .-popcount
