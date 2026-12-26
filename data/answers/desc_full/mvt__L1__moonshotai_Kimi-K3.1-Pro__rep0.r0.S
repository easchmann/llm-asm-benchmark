	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# Arguments:
	#   rdi = n, rsi = x1, rdx = x2
	#   rcx = y_1, r8 = y_2, r9 = A

	movq	%r9, %r11		# r11 = pointer to current row of A
	movq	%rdi, %r9
	andq	$-4, %r9		# r9 = largest multiple of 4 not exceeding n
	xorl	%r10d, %r10d		# r10 = row index i

.Lrow_test:
	cmpq	%rdi, %r10
	jae	.Ldone

	vbroadcastsd	(%r8,%r10,8), %ymm1	# y_2[i] in all four lanes
	vxorpd	%ymm0, %ymm0, %ymm0		# vector accumulator for x1[i]
	xorl	%eax, %eax			# j = 0

.Lvector_loop:
	cmpq	%r9, %rax
	jae	.Lreduce

	# Load four consecutive elements of the current row.
	vmovupd	(%r11,%rax,8), %ymm2

	# Accumulate four products for x1[i].
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	# x2[j:j+4] += A[i][j:j+4] * y_2[i].
	# Doing this for every row computes all column sums of A.
	vmovupd	(%rdx,%rax,8), %ymm4
	vmulpd	%ymm1, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%rax,8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	# Reduce the four double-precision lanes of ymm0 to one scalar.
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

.Lscalar_tail:
	cmpq	%rdi, %rax
	jae	.Lfinish_row

	vmovsd	(%r11,%rax,8), %xmm2

	# Tail contribution to the row dot product.
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	# Tail contribution to the appropriate column sum.
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	(%rdx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%rax,8)

	incq	%rax
	jmp	.Lscalar_tail

.Lfinish_row:
	# Add the completed row dot product to the initial x1[i].
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	leaq	(%r11,%rdi,8), %r11	# advance A by one row (n doubles)
	incq	%r10
	jmp	.Lrow_test

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
