	.text
	.p2align 5
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# System V: %rdi = n, %rsi = a, %rdx = out   (n >= 1)
	xorl	%ecx, %ecx			# i = 0
	movq	%rdi, %r9
	andq	$-4, %r9			# r9 = n & ~3  (elements handled by AVX2)
	vpxor	%ymm2, %ymm2, %ymm2		# carry (broadcast form) = 0
	testq	%r9, %r9
	je	.Lscalar			# n < 4 -> straight to scalar tail

	.p2align 4
.Lloop:
	vmovdqu	(%rsi,%rcx,8), %ymm0		# x = [x0,x1,x2,x3]
	vpslldq	$8, %ymm0, %ymm1		# [0, x0, 0, x2]
	vpaddq	%ymm1, %ymm0, %ymm0		# [x0, x0+x1, x2, x2+x3]
	vpermq	$0x55, %ymm0, %ymm1		# S = x0+x1 in all lanes
	vperm2i128 $0x08, %ymm1, %ymm1, %ymm1	# [0, 0, S, S]
	vpaddq	%ymm1, %ymm0, %ymm0		# [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
	vpaddq	%ymm2, %ymm0, %ymm0		# + prefix of all previous elements
	vmovdqu	%ymm0, (%rdx,%rcx,8)		# out[i..i+3]
	vpermq	$0xff, %ymm0, %ymm2		# new carry = out[i+3], broadcast
	addq	$4, %rcx
	cmpq	%rcx, %r9
	ja	.Lloop

.Lscalar:
	vmovq	%xmm2, %r8			# scalar carry (field of broadcast)
	cmpq	%rcx, %rdi
	jbe	.Ldone				# nothing left
.Lsloop:
	movq	(%rsi,%rcx,8), %rax
	addq	%r8, %rax
	movq	%rax, (%rdx,%rcx,8)
	movq	%rax, %r8
	incq	%rcx
	cmpq	%rcx, %rdi
	ja	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
