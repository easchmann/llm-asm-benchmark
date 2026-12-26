# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product:
#   for each row i: y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
# System V AMD64 calling convention:
#   rdi = nrows
#   rsi = ncols            (not needed)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y

	.text
	.globl spmv
	.type  spmv, @function
spmv:
	pushq	%rbx
	# fetch y from the stack (return address is at 0(%rsp), y at 8(%rsp);
	# after the push to keep %rbx, y sits at 16(%rsp))
	movq	16(%rsp), %r11
	movq	%rdi, %rbx		# %rbx = nrows
	xorl	%r10d, %r10d		# %r10 = row index i

.Lrow_loop:
	movq	(%rdx,%r10,8), %rax	# %rax = rowptr[i]   (start k)
	movq	8(%rdx,%r10,8), %rsi	# %rsi = rowptr[i+1] (end k)
	pxor	%xmm0, %xmm0		# accumulator = 0.0

	cmpq	%rsi, %rax
	jae	.Lstore			# empty row -> y[i] = 0

.Linner_loop:
	movsd	(%r8,%rax,8), %xmm1	# %xmm1 = val[k]
	movq	(%rcx,%rax,8), %rdi	# %rdi  = col[k]
	mulsd	(%r9,%rdi,8), %xmm1	# %xmm1 = val[k] * x[col[k]]
	addsd	%xmm1, %xmm0		# acc  += %xmm1
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Linner_loop

.Lstore:
	movsd	%xmm0, (%r11,%r10,8)	# y[i] = acc
	incq	%r10
	cmpq	%rbx, %r10
	jb	.Lrow_loop

	popq	%rbx
	ret
	.size	spmv, .-spmv
