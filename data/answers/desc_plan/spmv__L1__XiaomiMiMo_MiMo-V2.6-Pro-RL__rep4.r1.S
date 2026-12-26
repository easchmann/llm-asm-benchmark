# spmv: CSR sparse matrix - vector multiply
#   for each row i:  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
# System V AMD64 ABI: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
#                     r8=val, r9=x, 8(%rsp)=y.
#
# Registers:
#   rdi  rows remaining (count-down)
#   rdx  walking pointer &rowptr[i]   (NEVER clobbered inside the row body)
#   r10  walking pointer &y[i]
#   rax  current nonzero index k
#   rsi  end = rowptr[i+1]  (bound for both inner loops)
#   r11  scratch: column index col[k]
#   rcx / r8 / r9  constant bases col / val / x
#   xmm5 row sum, xmm0 scratch product
#
# The inner loop is 4x unrolled (independent loads run ahead of the
# dependency chain) but all additions go to one accumulator in increasing
# k order, so the result is bit-identical to the specified C loop.

	.section	.note.GNU-stack,"",@progbits

	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function
spmv:
	testq	%rdi, %rdi
	jle	.Ldone				# defensive: nrows >= 1
	movq	8(%rsp), %r10			# r10 = y

	.p2align 4
.Lrow:
	movq	(%rdx), %rax			# k   = rowptr[i]
	movq	8(%rdx), %rsi			# end = rowptr[i+1]
	addq	$8, %rdx			# -> &rowptr[i+1] (kept for next row)

	vxorpd	%xmm5, %xmm5, %xmm5		# sum = +0.0

	# at least 4 nonzeros left?  (k + 4 <= end)
	lea	4(%rax), %r11
	cmpq	%rsi, %r11
	ja	.Ltail

	.p2align 4
.Lunroll:					# 4 nonzeros per iteration
	# k + 0
	movq	(%rcx,%rax,8), %r11		# col[k]
	vmovsd	(%r9,%r11,8), %xmm0		# x[col[k]]
	vmulsd	(%r8,%rax,8), %xmm0, %xmm0	# * val[k]
	vaddsd	%xmm0, %xmm5, %xmm5		# sum +=

	# k + 1
	movq	8(%rcx,%rax,8), %r11
	vmovsd	(%r9,%r11,8), %xmm0
	vmulsd	8(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5

	# k + 2
	movq	16(%rcx,%rax,8), %r11
	vmovsd	(%r9,%r11,8), %xmm0
	vmulsd	16(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5

	# k + 3
	movq	24(%rcx,%rax,8), %r11
	vmovsd	(%r9,%r11,8), %xmm0
	vmulsd	24(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5

	addq	$4, %rax
	lea	4(%rax), %r11
	cmpq	%rsi, %r11
	jbe	.Lunroll

.Ltail:						# 0 .. 3 remaining nonzeros
	cmpq	%rsi, %rax
	jae	.Lstore
.Ltail_loop:
	movq	(%rcx,%rax,8), %r11
	vmovsd	(%r9,%r11,8), %xmm0
	vmulsd	(%r8,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5
	addq	$1, %rax
	cmpq	%rsi, %rax
	jb	.Ltail_loop

.Lstore:
	vmovsd	%xmm5, (%r10)			# y[i] = sum
	addq	$8, %r10
	decq	%rdi
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	spmv, .-spmv
