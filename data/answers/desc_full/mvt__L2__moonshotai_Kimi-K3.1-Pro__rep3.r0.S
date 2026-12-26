	.text
	.p2align	4,,15
	.globl	mvt
	.type	mvt, @function
mvt:
	# Arguments:
	#   rdi = n, rsi = x1, rdx = x2
	#   rcx = y_1, r8 = y_2, r9 = A

	pushq	%r12
	pushq	%r13

	movq	%rdi, %r12
	andq	$-4, %r12		# n rounded down to a multiple of 4

	movq	%rdi, %r13
	shlq	$3, %r13		# size of one matrix row in bytes

	movq	%r9, %r11		# pointer to current row of A
	xorl	%r10d, %r10d		# i = 0

.Lrow_loop:
	# Keep y_2[i] broadcast in all four lanes throughout the row.
	vbroadcastsd	(%r8,%r10,8), %ymm3
	vxorpd	%ymm0, %ymm0, %ymm0	# four partial dot-product sums
	xorl	%eax, %eax		# j = 0

.Lvector_loop:
	cmpq	%r12, %rax
	jae	.Lreduce_sum

	# Load four consecutive elements of the current matrix row.
	vmovupd	(%r11,%rax,8), %ymm1

	# Accumulate A[i,j] * y_1[j] for the x1 dot product.
	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# x2[j:j+3] += A[i,j:j+3] * y_2[i].
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%rdx,%rax,8), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce_sum:
	# Reduce the four vector accumulators to one scalar in xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%rdi, %rax
	jae	.Lrow_done

	vmovsd	(%r11,%rax,8), %xmm1	# A[i,j]

	# Add A[i,j] * y_1[j] to the dot product.
	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# x2[j] += A[i,j] * y_2[i].
	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	(%rdx,%rax,8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)

	incq	%rax
	jmp	.Lscalar_loop

.Lrow_done:
	# Add the completed matrix-vector product element to x1[i].
	vmovsd	(%rsi,%r10,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	incq	%r10
	addq	%r13, %r11
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	popq	%r13
	popq	%r12
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
