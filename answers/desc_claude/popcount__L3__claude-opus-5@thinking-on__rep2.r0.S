/* call-id: 491611 */
/* void popcount(long n, const unsigned long *a, long *counts) */

	.section .rodata
	.align 16
.LC_lut:
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.LC_mask:
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.text
	.globl popcount
	.type popcount, @function
popcount:
	/* rdi = n, rsi = a, rdx = counts */
	testq	%rdi, %rdi
	jle	.Lret

	vbroadcasti128	.LC_lut(%rip), %ymm3	/* nibble popcount table */
	vbroadcasti128	.LC_mask(%rip), %ymm4	/* 0x0f per byte        */
	vpxor	%xmm5, %xmm5, %xmm5		/* zero for vpsadbw      */

	xorq	%rax, %rax			/* element index */
	movq	%rdi, %rcx
	andq	$-4, %rcx			/* number of elements done by the vector loop */
	je	.Ltail

	.p2align 4
.Lloop:
	vmovdqu	(%rsi,%rax,8), %ymm0		/* 4 x 64-bit words */

	vpand	%ymm4, %ymm0, %ymm1		/* low nibbles  */
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm4, %ymm2, %ymm2		/* high nibbles */

	vpshufb	%ymm1, %ymm3, %ymm1		/* table lookup -> per-nibble counts */
	vpshufb	%ymm2, %ymm3, %ymm2
	vpaddb	%ymm2, %ymm1, %ymm1		/* per-byte popcounts (0..8) */

	vpsadbw	%ymm5, %ymm1, %ymm1		/* horizontal sum of 8 bytes per qword */

	vmovdqu	%ymm1, (%rdx,%rax,8)		/* 4 x 64-bit counts */

	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop

.Ltail:
	cmpq	%rdi, %rax
	jae	.Ldone

	.p2align 4
.Ltailloop:
	movq	(%rsi,%rax,8), %r8
	/* SWAR popcount */
	movq	%r8, %r9
	shrq	$1, %r9
	movabsq	$0x5555555555555555, %r10
	andq	%r10, %r9
	subq	%r9, %r8

	movabsq	$0x3333333333333333, %r10
	movq	%r8, %r9
	shrq	$2, %r9
	andq	%r10, %r9
	andq	%r10, %r8
	addq	%r9, %r8

	movq	%r8, %r9
	shrq	$4, %r9
	addq	%r9, %r8
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	andq	%r10, %r8

	movabsq	$0x0101010101010101, %r10
	imulq	%r10, %r8
	shrq	$56, %r8

	movq	%r8, (%rdx,%rax,8)

	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltailloop

.Ldone:
	vzeroupper
.Lret:
	ret
	.size popcount, .-popcount
	.section .note.GNU-stack,"",@progbits
