# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product.  Scalar double math with a 2-way
# unrolled inner loop using two independent accumulation chains to
# reduce dependency-chain stalls.
#
# System V AMD64 register usage:
#   %rdi = nrows
#   %rsi = ncols (unused computationally; clobbered as scratch)
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   8(%rsp) at entry = y
#
# Internally:
#   %r10 = row index i
#   %r11 = current y write pointer
#   %rax = k (index into col/val)
#   %rbx, %r12 = scratch col indices (callee-saved, saved on stack)
#   %xmm0, %xmm3 = accumulators
#   %xmm1, %xmm2 = products

	.text
	.globl spmv
spmv:
	push	%rbx
	push	%r12
	mov	24(%rsp), %r11		# y = 8(%rsp at entry) + 16 bytes of pushes
	xor	%r10d, %r10d		# i = 0

.Lrow_loop:
	mov	(%rdx,%r10,8), %rax	# k = rowptr[i]
	mov	8(%rdx,%r10,8), %rsi	# rowptr[i+1]
	sub	%rax, %rsi		# rsi = number of nonzeros in this row
	pxor	%xmm0, %xmm0		# s_lo = 0.0
	pxor	%xmm3, %xmm3		# s_hi = 0.0

	# Peel one element if the row has an odd number of nonzeros,
	# so the main loop processes pairs.
	test	$1, %rsi
	jz	.Lpair_prep
	mov	(%rcx,%rax,8), %rbx	# c = col[k]
	movsd	(%r8,%rax,8), %xmm1	# v = val[k]
	mulsd	(%r9,%rbx,8), %xmm1	# v *= x[c]
	addsd	%xmm1, %xmm0		# s_lo += v
	add	$2, %rax
	sub	$2, %rsi
	jnz	.Lpair_loop
	jmp	.Lrow_store

.Lpair_prep:
	test	%rsi, %rsi
	jz	.Lrow_store

.Lpair_loop:
	mov	(%rcx,%rax,8), %rbx	# c0 = col[k]
	movsd	(%r8,%rax,8), %xmm1	# v0 = val[k]
	mulsd	(%r9,%rbx,8), %xmm1	# v0 *= x[c0]
	mov	8(%rcx,%rax,8), %r12	# c1 = col[k+1]
	movsd	8(%r8,%rax,8), %xmm2	# v1 = val[k+1]
	mulsd	8(%r9,%r12,8), %xmm2	# v1 *= x[c1]
	addsd	%xmm1, %xmm0		# s_lo += v0
	addsd	%xmm2, %xmm3		# s_hi += v1
	add	$2, %rax
	sub	$2, %rsi
	jnz	.Lpair_loop

.Lrow_store:
	addsd	%xmm3, %xmm0		# s = s_lo + s_hi
	movsd	%xmm0, (%r11)		# y[i] = s
	add	$8, %r11
	inc	%r10
	cmp	%rdi, %r10
	jb	.Lrow_loop

	pop	%r12
	pop	%rbx
	ret
	.size	spmv, .-spmv
