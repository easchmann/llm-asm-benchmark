	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%ecx, %ecx
	movq	%rdi, %r9
	andq	$-4, %r9

	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm3, %ymm3, %ymm3

.Lvector_loop:
	cmpq	%r9, %rcx
	jae	.Lvector_done

	vmovdqu	(%rsi,%rcx,8), %ymm0
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	vpermq	$0x55, %ymm0, %ymm1
	vpblendd	$0xf0, %ymm1, %ymm3, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	vpaddq	%ymm2, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rcx,8)
	vpermq	$0xff, %ymm0, %ymm2

	addq	$4, %rcx
	jmp	.Lvector_loop

.Lvector_done:
	vmovq	%xmm2, %r8

.Lscalar_loop:
	cmpq	%rdi, %rcx
	jae	.Ldone

	addq	(%rsi,%rcx,8), %r8
	movq	%r8, (%rdx,%rcx,8)
	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
