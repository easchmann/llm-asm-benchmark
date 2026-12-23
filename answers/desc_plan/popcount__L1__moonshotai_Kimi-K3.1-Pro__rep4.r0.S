	.text
	.globl	popcount
	.type	popcount, @function
	.p2align	4
popcount:
	movq	%rdi, %r8
	cmpq	$4, %r8
	jb	.Ltail_test

	vmovdqa	.Lbyte_mask(%rip), %ymm5
	vmovdqa	.Lnibble_table(%rip), %ymm4
	vpxor	%ymm6, %ymm6, %ymm6

	.p2align	4
.Lvector_loop:
	vmovdqu	(%rsi), %ymm0

	/* Split every byte into its low and high nibbles. */
	vpand	%ymm5, %ymm0, %ymm2
	vpsrlw	$4, %ymm0, %ymm1
	vpand	%ymm5, %ymm1, %ymm1

	/* Look up the popcount of each nibble. */
	vpshufb	%ymm2, %ymm4, %ymm2
	vpshufb	%ymm1, %ymm4, %ymm1
	vpaddb	%ymm1, %ymm2, %ymm2

	/* Sum each group of eight byte counts into one qword. */
	vpsadbw	%ymm6, %ymm2, %ymm0
	vmovdqu	%ymm0, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lvector_loop

.Ltail_test:
	testq	%r8, %r8
	je	.Ldone

	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0f0f0f0f0f0f0f0f, %r11
	movabsq	$0x0101010101010101, %rcx

	.p2align	4
.Lscalar_loop:
	movq	(%rsi), %rax

	movq	%rax, %rdi
	shrq	$1, %rdi
	andq	%r9, %rdi
	subq	%rdi, %rax

	movq	%rax, %rdi
	shrq	$2, %rdi
	andq	%r10, %rdi
	andq	%r10, %rax
	addq	%rdi, %rax

	movq	%rax, %rdi
	shrq	$4, %rdi
	addq	%rdi, %rax
	andq	%r11, %rax

	imulq	%rcx, %rax
	shrq	$56, %rax
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.p2align	5
.Lbyte_mask:
	.rept	32
	.byte	0x0f
	.endr

.Lnibble_table:
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4

	.section	.note.GNU-stack,"",@progbits
