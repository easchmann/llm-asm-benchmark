	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	xorl	%r10d, %r10d		# i = 0

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	# Four dot-product accumulators.
	vbroadcastsd	(%r8,%r10,8), %ymm3	# y_2[i] in all lanes.

	xorl	%r11d, %r11d		# j = 0

.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lreduce

	# Accumulate four elements of A[i,:] * y_1.
	vmovupd	(%r9,%r11,8), %ymm4
	vmovupd	(%rcx,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# Add A[i,j]*y_2[i] to x2[j] for four columns.
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%rdx,%r11,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	# Reduce the four double-precision lanes in ymm2.
	vextractf128	$1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lfinish_row

	vmovsd	(%r9,%r11,8), %xmm4	# A[i][j]

	# Add A[i][j] * y_1[j] to the dot product.
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	# x2[j] += A[i][j] * y_2[i].
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lscalar_loop

.Lfinish_row:
	# x1[i] += A[i,:] * y_1.
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9	# Advance A by one row (8*n bytes).
	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
