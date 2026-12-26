	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	test	%rdi, %rdi
	jle	.Lret

	mov	%rdi, %r8		# r8 = n - 3  (vector loop runs while i < r8)
	sub	$3, %r8
	xor	%ecx, %ecx		# i = 0
	vpxor	%ymm3, %ymm3, %ymm3	# running total, broadcast in all 4 lanes

	cmp	%rcx, %r8
	jle	.Ltail_prep

.Lvloop:
	vmovdqu	(%rsi,%rcx,8), %ymm0		# x = [a, b, c, d]

	# prefix sum within each 128-bit half: x = [a, a+b, c, c+d]
	vpslldq	$8, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	# carry of low half into high half: x = [a, a+b, a+b+c, a+b+c+d]
	vpsrldq	$8, %xmm0, %xmm1		# [a+b, 0]
	vpunpcklqdq %xmm1, %xmm1, %xmm1		# [a+b, a+b]
	vxorpd	%ymm2, %ymm2, %ymm2
	vinserti128 $1, %xmm1, %ymm2, %ymm2	# [0, 0, a+b, a+b]
	vpaddq	%ymm2, %ymm0, %ymm0

	vpaddq	%ymm3, %ymm0, %ymm0		# add running total
	vmovdqu	%ymm0, (%rdx,%rcx,8)

	vpermq	$0xFF, %ymm0, %ymm3		# broadcast lane 3 = new total

	add	$4, %rcx
	cmp	%rcx, %r8
	jg	.Lvloop

.Ltail_prep:
	vmovq	%xmm3, %rax			# scalar running total

	# scalar remainder loop (0 to 3 elements)
.Ltail:
	cmp	%rdi, %rcx
	jge	.Lret
	add	(%rsi,%rcx,8), %rax
	mov	%rax, (%rdx,%rcx,8)
	inc	%rcx
	jmp	.Ltail

.Lret:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
	.section .note.GNU-stack,"",@progbits
