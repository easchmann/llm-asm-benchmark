	.text
	.globl	fwd_bwd_apply
	.type	fwd_bwd_apply, @function
fwd_bwd_apply:
	# Arguments:
	#   rdi = w, rsi = g, rdx = M, rcx = cols
	#   r8  = h, r9  = z, 8(%rsp) = rows
	#
	# Process one matrix column at a time:
	#   g[i] += M[j*rows+i] * w[j]
	#   h[j]  = sum_i M[j*rows+i] * z[i]

	movq	8(%rsp), %r10		# rows
	movq	%r10, %r11
	andq	$-4, %r11		# number of rows in the vectorized part

	# g is output-only, so initialize all of it to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# row index

.Lzero_vectors:
	cmpq	%r11, %rax
	jae	.Lzero_scalar
	vmovupd	%ymm0, (%rsi,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vectors

.Lzero_scalar:
	cmpq	%r10, %rax
	jae	.Lcolumn_loop
	vmovsd	%xmm0, (%rsi,%rax,8)
	incq	%rax
	jmp	.Lzero_scalar

.Lcolumn_loop:
	vbroadcastsd	(%rdi), %ymm1	# w[j] in all four lanes
	vxorpd	%ymm2, %ymm2, %ymm2	# vector accumulator for h[j]
	xorl	%eax, %eax		# row index

.Lrow_vectors:
	cmpq	%r11, %rax
	jae	.Lreduce_dot

	vmovupd	(%rdx,%rax,8), %ymm0	# four elements of M column j
	vmovupd	(%r9,%rax,8), %ymm3	# four elements of z

	# Accumulate the transpose product.
	vmulpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	# Accumulate the forward product into g.
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	(%rsi,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rax,8)

	addq	$4, %rax
	jmp	.Lrow_vectors

.Lreduce_dot:
	# Reduce the four h accumulators to one scalar.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Lrow_scalar:
	cmpq	%r10, %rax
	jae	.Lstore_h

	vmovsd	(%rdx,%rax,8), %xmm0	# M[j*rows+i]

	# g[i] += M[j*rows+i] * w[j]
	vmulsd	%xmm1, %xmm0, %xmm4
	vaddsd	(%rsi,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%rax,8)

	# h[j] += M[j*rows+i] * z[i]
	vmulsd	(%r9,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2

	incq	%rax
	jmp	.Lrow_scalar

.Lstore_h:
	vmovsd	%xmm2, (%r8)

	addq	$8, %rdi		# next w[j]
	addq	$8, %r8			# next h[j]
	leaq	(%rdx,%r10,8), %rdx	# next matrix column
	decq	%rcx
	jne	.Lcolumn_loop

	vzeroupper
	ret
	.size	fwd_bwd_apply, .-fwd_bwd_apply

	.section	.note.GNU-stack,"",@progbits
