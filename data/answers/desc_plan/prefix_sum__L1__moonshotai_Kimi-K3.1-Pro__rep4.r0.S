	.section .rodata
	.p2align 5
.Lprefix_mask:
	.quad	0, 0, -1, -1

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	movq	%rdi, %r8
	andq	$-4, %r8
	xorl	%ecx, %ecx
	vpxor	%ymm2, %ymm2, %ymm2
	vmovdqa	.Lprefix_mask(%rip), %ymm3

	testq	%r8, %r8
	je	.Ltail_start

.Lvector_loop:
	vmovdqu	(%rsi,%rcx,8), %ymm0

	/* [a,b,c,d] -> [a,a+b,c,c+d]. */
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	/* Add a+b to the upper two lanes. */
	vpermq	$0x55, %ymm0, %ymm1
	vpand	%ymm3, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	/* Add the sum of all preceding blocks. */
	vpaddq	%ymm2, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rcx,8)

	/* Broadcast the new total running sum. */
	vpermq	$0xff, %ymm0, %ymm2

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lvector_loop

.Ltail_start:
	vmovq	%xmm2, %rax
	cmpq	%rdi, %rcx
	jae	.Ldone

.Ltail_loop:
	addq	(%rsi,%rcx,8), %rax
	movq	%rax, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
