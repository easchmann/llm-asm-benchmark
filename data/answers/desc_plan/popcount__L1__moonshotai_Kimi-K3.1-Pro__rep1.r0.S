	.section .rodata
	.p2align 5
.Lnibble_mask:
	.fill	32, 1, 0x0f
.Lnibble_popcount:
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4

	.text
	.p2align 4
	.globl	popcount
	.type	popcount, @function
popcount:
	xorl	%ecx, %ecx
	movq	%rdi, %r8
	andq	$-4, %r8
	je	.Lscalar_tail

	vmovdqu	.Lnibble_mask(%rip), %ymm3
	vmovdqu	.Lnibble_popcount(%rip), %ymm4
	vpxor	%ymm5, %ymm5, %ymm5

.Lvector_loop:
	vmovdqu	(%rsi,%rcx,8), %ymm0

	/* Extract the low and high nibbles of every byte. */
	vpand	%ymm3, %ymm0, %ymm1
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm3, %ymm2, %ymm2

	/* Look up both nibble counts and add them bytewise. */
	vpshufb	%ymm1, %ymm4, %ymm1
	vpshufb	%ymm2, %ymm4, %ymm2
	vpaddb	%ymm2, %ymm1, %ymm1

	/* Sum each group of eight byte counts into one qword. */
	vpsadbw	%ymm5, %ymm1, %ymm0
	vmovdqu	%ymm0, (%rdx,%rcx,8)

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvector_loop

.Lscalar_tail:
	cmpq	%rdi, %rcx
	jae	.Ldone

.Lscalar_loop:
	movq	(%rsi,%rcx,8), %rax

	/* x -= (x >> 1) & 0x5555555555555555. */
	movq	%rax, %r9
	shrq	$1, %r9
	movabsq	$0x5555555555555555, %r10
	andq	%r10, %r9
	subq	%r9, %rax

	/* Combine adjacent two-bit fields. */
	movq	%rax, %r9
	movabsq	$0x3333333333333333, %r10
	andq	%r10, %rax
	shrq	$2, %r9
	andq	%r10, %r9
	addq	%r9, %rax

	/* Produce one population count per byte. */
	movq	%rax, %r9
	shrq	$4, %r9
	addq	%r9, %rax
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	andq	%r10, %rax

	/* Sum the byte counts in the most significant byte. */
	movabsq	$0x0101010101010101, %r10
	imulq	%r10, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
