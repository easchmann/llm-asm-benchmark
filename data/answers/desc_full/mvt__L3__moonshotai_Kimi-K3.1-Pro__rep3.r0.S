	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%r12

	# r12 = n rounded down to a multiple of four.
	movq	%rdi, %r12
	andq	$-4, %r12

	xorl	%r10d, %r10d		# i = 0
	movq	%r9, %r11		# r11 = &A[i][0]

	.p2align	4
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# four partial sums for x1[i]
	vbroadcastsd	(%r8,%r10,8), %ymm2	# y_2[i] in all lanes

	xorl	%eax, %eax		# j = 0
	cmpq	%r12, %rax
	jae	.Ltail_test

	.p2align	4
.Lvector_loop:
	vmovupd	(%r11,%rax,8), %ymm1	# A[i][j..j+3]

	# Accumulate A[i][j] * y_1[j] for the x1 dot product.
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	# x2[j] += A[i][j] * y_2[i].
	vmovupd	(%rdx,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdx,%rax,8)

	addq	$4, %rax
	cmpq	%r12, %rax
	jb	.Lvector_loop

	# Horizontal reduction of the four dot-product partial sums.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	.p2align	4
.Ltail_test:
	cmpq	%rdi, %rax
	jae	.Lrow_done

	# Scalar remainder for the current row.
	vmovsd	(%r11,%rax,8), %xmm1
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	vmovsd	(%rdx,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%rax,8)

	incq	%rax
	jmp	.Ltail_test

.Lrow_done:
	# Add the completed matrix-vector product element to x1[i].
	vmovsd	(%rsi,%r10,8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%r10,8)

	incq	%r10
	leaq	(%r11,%rdi,8), %r11	# advance A by one row
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	popq	%r12
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
