	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	xorl	%ecx, %ecx		/* element index */

	/* Number of elements handled by the four-element AVX2 loop. */
	movq	%rdi, %r8
	andq	$-4, %r8
	testq	%r8, %r8
	jz	.Ltail

	vmovdqa	.Lnibble_mask(%rip), %ymm4
	vmovdqa	.Lpopcount_lut(%rip), %ymm5
	vpxor	%ymm6, %ymm6, %ymm6

	.p2align 4
.Lvector_loop:
	vmovdqu	(%rsi,%rcx,8), %ymm0

	/* Form low- and high-nibble indices for every byte. */
	vpand	%ymm4, %ymm0, %ymm1
	vpsrlw	$4, %ymm0, %ymm0
	vpand	%ymm4, %ymm0, %ymm0

	/* Look up both nibble populations, then sum them bytewise. */
	vpshufb	%ymm1, %ymm5, %ymm2
	vpshufb	%ymm0, %ymm5, %ymm0
	vpaddb	%ymm0, %ymm2, %ymm0

	/* Each result qword is the sum of its eight byte populations. */
	vpsadbw	%ymm6, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rcx,8)

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvector_loop

.Ltail:
	cmpq	%rdi, %rcx
	jae	.Ldone

	/* At most three elements remain.  Use scalar SWAR popcounts. */
	subq	%rcx, %rdi
	leaq	(%rsi,%rcx,8), %rsi
	leaq	(%rdx,%rcx,8), %rdx

	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	movabsq	$0x0101010101010101, %r11

.Ltail_loop:
	movq	(%rsi), %rax

	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rax
	andq	%r9, %rcx
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	imulq	%r11, %rax
	shrq	$56, %rax
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.balign	32
.Lpopcount_lut:
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lnibble_mask:
	.long	0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f
	.long	0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f

	.section	.note.GNU-stack,"",@progbits
