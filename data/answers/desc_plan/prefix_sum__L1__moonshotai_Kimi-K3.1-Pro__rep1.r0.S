	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax              # i = 0
	movq	%rdi, %rcx
	andq	$-4, %rcx               # V = n rounded down to a multiple of 4

	vpxor	%ymm2, %ymm2, %ymm2     # broadcast running sum = 0
	vpxor	%ymm3, %ymm3, %ymm3     # zero vector

.Lvector_loop:
	cmpq	%rcx, %rax
	jae	.Ltail_start

	vmovdqu	(%rsi,%rax,8), %ymm0    # [x0, x1, x2, x3]

	# Scan independently within each 128-bit half:
	# [x0, x0+x1, x2, x2+x3].
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	# Form [0, 0, x0+x1, x0+x1] and complete the local scan.
	vpermq	$0x55, %ymm0, %ymm1
	vpblendd $0xf0, %ymm1, %ymm3, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	# Include the sum preceding this vector.
	vpaddq	%ymm2, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rax,8)

	# Broadcast the new running sum for the next iteration.
	vpermq	$0xff, %ymm0, %ymm2

	addq	$4, %rax
	jmp	.Lvector_loop

.Ltail_start:
	vmovq	%xmm2, %r8              # scalar running sum

.Ltail_loop:
	cmpq	%rdi, %rax
	jae	.Ldone
	addq	(%rsi,%rax,8), %r8
	movq	%r8, (%rdx,%rax,8)
	incq	%rax
	jmp	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
