	.text
	.globl	fwd_bwd_apply
	.type	fwd_bwd_apply, @function
fwd_bwd_apply:
	# Arguments:
	#   rdi = w, rsi = g, rdx = M, rcx = cols
	#   r8  = h, r9  = z, 8(%rsp) = rows

	movq	8(%rsp), %r10		# r10 = rows
	movq	%rcx, %r11		# r11 = columns remaining

	# Initialize g to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r10, %rcx
	movq	%rsi, %rax

.Lzero_vector_test:
	cmpq	$4, %rcx
	jb	.Lzero_tail
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %rcx
	jmp	.Lzero_vector_test

.Lzero_tail:
	testq	%rcx, %rcx
	je	.Lzero_done
.Lzero_scalar:
	movq	$0, (%rax)
	addq	$8, %rax
	decq	%rcx
	jne	.Lzero_scalar

.Lzero_done:
	# Process one matrix column at a time.  This both adds w[j] times
	# the column to g and accumulates the column's dot product with z.
.Lcolumn:
	xorl	%eax, %eax		# rax = row index
	movq	%r10, %rcx		# rcx = rows remaining in this column
	vbroadcastsd (%rdi), %ymm1	# ymm1 = w[j] in every lane
	vxorpd	%ymm2, %ymm2, %ymm2	# vector partial sums for h[j]
	vxorpd	%xmm6, %xmm6, %xmm6	# scalar partial sum for h[j]

.Lcolumn_vector_test:
	cmpq	$4, %rcx
	jb	.Lcolumn_tail

	vmovupd	(%rdx,%rax,8), %ymm3	# four elements of M
	vmulpd	%ymm1, %ymm3, %ymm4	# M elements times w[j]
	vmovupd	(%rsi,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rsi,%rax,8)

	vmovupd	(%r9,%rax,8), %ymm4	# corresponding elements of z
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$4, %rax
	subq	$4, %rcx
	jmp	.Lcolumn_vector_test

.Lcolumn_tail:
	testq	%rcx, %rcx
	je	.Lcolumn_reduce

.Lcolumn_scalar:
	vmovsd	(%rdx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm4
	vaddsd	(%rsi,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%rax,8)

	vmulsd	(%r9,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6

	incq	%rax
	decq	%rcx
	jne	.Lcolumn_scalar

.Lcolumn_reduce:
	# Horizontally sum the four vector partial sums, then add the
	# scalar tail sum, and store h[j].
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8)

	leaq	(%rdx,%r10,8), %rdx	# advance to the next M column
	addq	$8, %rdi		# next w element
	addq	$8, %r8			# next h element
	decq	%r11
	jne	.Lcolumn

	vzeroupper
	ret
	.size	fwd_bwd_apply, .-fwd_bwd_apply

	.section	.note.GNU-stack,"",@progbits
