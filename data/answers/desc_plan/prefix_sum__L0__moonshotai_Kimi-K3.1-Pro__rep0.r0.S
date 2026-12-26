	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
	.p2align	4
prefix_sum:
	xorl	%eax, %eax
	movq	%rdi, %rcx
	andq	$-4, %rcx

	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm3, %ymm3, %ymm3

.Lvector_loop:
	cmpq	%rcx, %rax
	jge	.Lremainder_setup

	vmovdqu	(%rsi,%rax,8), %ymm0

	/* Inclusive prefix sums within the two 128-bit lanes. */
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	/* Add x0+x1 to the upper 128-bit lane. */
	vpermq	$0x55, %ymm0, %ymm1
	vpblendd	$0xf0, %ymm1, %ymm3, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	/* Incorporate the sum preceding this four-element block. */
	vpaddq	%ymm2, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rax,8)

	/* Broadcast the last result as the carry for the next block. */
	vpermq	$0xff, %ymm0, %ymm2

	addq	$4, %rax
	jmp	.Lvector_loop

.Lremainder_setup:
	vmovq	%xmm2, %r8

.Lscalar_loop:
	cmpq	%rdi, %rax
	jge	.Ldone

	movq	(%rsi,%rax,8), %r9
	addq	%r9, %r8
	movq	%r8, (%rdx,%rax,8)

	incq	%rax
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
