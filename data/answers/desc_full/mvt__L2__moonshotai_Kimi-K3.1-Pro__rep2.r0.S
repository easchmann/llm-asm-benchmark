	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# Arguments:
	#   rdi = n
	#   rsi = x1
	#   rdx = x2
	#   rcx = y_1
	#   r8  = y_2
	#   r9  = A
	#
	# For each row i, compute its contribution to both results:
	#   x1[i]    += sum_j A[i,j] * y_1[j]
	#   x2[j]    += A[i,j] * y_2[i]       for every j

	movq	%r9, %rax		# rax = pointer to current row of A
	movq	%rdi, %r9
	andq	$-4, %r9		# r9 = largest multiple of 4 <= n
	xorl	%r10d, %r10d		# i = 0

	.p2align 4
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# vector dot-product accumulator
	vbroadcastsd	(%r8,%r10,8), %ymm3	# y_2[i] in all four lanes
	xorl	%r11d, %r11d		# j = 0

	.p2align 4
.Lvector_loop:
	cmpq	%r9, %r11
	jae	.Lvector_done

	vmovupd	(%rax,%r11,8), %ymm1	# A[i,j:j+4]

	# Accumulate four products for x1[i].
	vmulpd	(%rcx,%r11,8), %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# Apply this row's contribution to four elements of x2.
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%rdx,%r11,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%r11,8)

	addq	$4, %r11
	jmp	.Lvector_loop

.Lvector_done:
	# Reduce the four double-precision accumulator lanes to xmm0[0].
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	.p2align 4
.Ltail_loop:
	cmpq	%rdi, %r11
	jae	.Lrow_done

	vmovsd	(%rax,%r11,8), %xmm1	# A[i,j]

	# Dot-product tail for x1[i].
	vmulsd	(%rcx,%r11,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# Scalar tail for x2[j].
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%rdx,%r11,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%r11,8)

	incq	%r11
	jmp	.Ltail_loop

.Lrow_done:
	# Add the completed matrix-vector product element to x1[i].
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	incq	%r10
	leaq	(%rax,%rdi,8), %rax	# advance A by one row
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
