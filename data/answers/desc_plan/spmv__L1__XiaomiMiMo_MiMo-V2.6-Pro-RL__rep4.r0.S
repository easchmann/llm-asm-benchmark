# CSR SpMV:  y[i] = sum(k = rowptr[i] .. rowptr[i+1]-1) val[k] * x[col[k]]
#
# System V AMD64 ABI: rdi=nrows, rsi=ncols(unused), rdx=rowptr, rcx=col,
# r8=val, r9=x, 8(%rsp)=y.
#
# Note: the reduction is kept strictly sequential (one accumulator, k in
# increasing order) so the result is bit-identical to the C loop of the
# specification.  The inner loop is nevertheless 4x unrolled (4 column/value
# loads and 4 products executed back-to-back) so that independent loads can
# run ahead of the dependency chain; a scalar tail of n & 3 elements handles
# the remainder exactly as in the plan's bounds model.

	.section	.note.GNU-stack,"",@progbits

	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function
spmv:
	testq	%rdi, %rdi
	jle	.Ldone				# defensive: nrows >= 1
	movq	8(%rsp), %r10			# r10 = y (walking pointer)

	.p2align 4
.Lrow:
	movq	(%rdx), %rax			# k     = rowptr[i]
	movq	8(%rdx), %rsi			# end   = rowptr[i+1]
	addq	$8, %rdx			# rowptr walker -> &rowptr[i+1]
	movq	%rsi, %r11			# n     = end - k
	subq	%rax, %r11
	andq	$3, %r11			# ntail = n & 3
	subq	%r11, %rsi			# kend4 = end - ntail = k + 4*(n/4)

	vxorpd	%xmm5, %xmm5, %xmm5		# sum = +0.0

	cmpq	%rsi, %rax			# any full block of 4?
	jae	.Ltail

	.p2align 4
.Lunroll:					# 4 nonzeros per iteration
	# k + 0
	movq	(%rcx,%rax,8), %rdx		# col[k]
	vmovsd	(%r9,%rdx,8), %xmm0		# x[col[k]]
	vmulsd	(%r8,%rax,8), %xmm0, %xmm0	# * val[k]
	vaddsd	%xmm0, %xmm5, %xmm5		# sum += (sequential order)

	# k + 1
	movq	8(%rcx,%rax,8), %rdx
	vmovsd	(%r9,%rdx,8), %xmm0
	vmulsd	8(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5

	# k + 2
	movq	16(%rcx,%rax,8), %rdx
	vmovsd	(%r9,%rdx,8), %xmm0
	vmulsd	16(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5

	# k + 3
	movq	24(%rcx,%rax,8), %rdx
	vmovsd	(%r9,%rdx,8), %xmm0
	vmulsd	24(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5

	addq	$4, %rax
	cmpq	%rsi, %rax
	jb	.Lunroll

.Ltail:						# ntail in [0 .. 3]
	testq	%r11, %r11
	jz	.Lstore
.Ltail_loop:
	movq	(%rcx,%rax,8), %rdx
	vmovsd	(%r9,%rdx,8), %xmm0
	vmulsd	(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5
	addq	$1, %rax
	decq	%r11
	jnz	.Ltail_loop

.Lstore:
	vmovsd	%xmm5, (%r10)			# y[i] = sum
	addq	$8, %r10
	decq	%rdi
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	spmv, .-spmv
