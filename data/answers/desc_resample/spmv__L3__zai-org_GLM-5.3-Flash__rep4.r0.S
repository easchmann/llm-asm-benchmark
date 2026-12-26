# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector multiply: y = A * x
# AT&T syntax, GNU assembler, System V AMD64 ABI.
#
# Arguments:
#   rdi = nrows
#   rsi = ncols (unused by the algorithm)
#   rdx = rowptr (nrows+1 entries)
#   rcx = col    (column indices, long)
#   r8  = val    (nonzero values, double)
#   r9  = x      (input vector, double)
#   56(%rsp) after pushes = y (output vector, double)

	.text
	.globl spmv
spmv:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Set up pointers
	mov	%rdx, %rbx		# rbx = current &rowptr[i]
	mov	%rcx, %r12		# r12 = col base
	mov	%r8,  %r13		# r13 = val base
	mov	%r9,  %r14		# r14 = x base
	mov	56(%rsp), %r15		# r15 = y base (6 pushes: ret addr at 48(%rsp))

	# rbp = rowptr + nrows (one-past the last row start we need to read)
	lea	(%rbx,%rdi,8), %rbp

.Lrow_loop:
	# accumulator for this row
	pxor	%xmm0, %xmm0		# sum = 0.0

	# rax = rowptr[i] (start index of this row's nonzeros)
	mov	(%rbx), %rax
	cmp	8(%rbx), %rax		# compare with rowptr[i+1]
	jae	.Lrow_empty		# empty row -> sum stays 0

.Lnz_loop:
	# load column index of k-th nonzero
	mov	(%r12,%rax,8), %r10	# r10 = col[k]
	# load x[col[k]]
	movsd	(%r14,%r10,8), %xmm1	# xmm1 = x[col[k]]
	# multiply by val[k] and accumulate
	mulsd	(%r13,%rax,8), %xmm1	# xmm1 *= val[k]
	addsd	%xmm1, %xmm0		# sum += xmm1
	inc	%rax
	cmp	8(%rbx), %rax
	jb	.Lnz_loop

.Lrow_empty:
	# store result of row i
	movsd	%xmm0, (%r15)
	add	$8, %r15		# advance y
	add	$8, %rbx		# advance rowptr pointer
	cmp	%rbp, %rbx
	jb	.Lrow_loop

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.type	spmv, @function
	.size	spmv, .-spmv
