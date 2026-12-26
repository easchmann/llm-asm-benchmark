# spmv.s -- CSR sparse matrix - dense vector multiply, y = A * x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Each row i: y[i] = sum over k in [rowptr[i], rowptr[i+1]) of val[k]*x[col[k]]
# Empty rows produce exactly 0.0. Elements are accumulated in stored order,
# so results are bit-for-bit identical to the naive C implementation.

	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function

# System V AMD64 arguments on entry:
#   %rdi = nrows         %rsi = ncols
#   %rdx = rowptr        %rcx = col
#   %r8  = val           %r9  = x
#   8(%rsp) = y          (7th argument, on the stack)
spmv:
	push	%rbx			# callee-saved: y output cursor
	push	%r13			# callee-saved: rowptr end sentinel

	mov	24(%rsp), %rbx		# %rbx = y
	lea	(%rdx,%rdi,8), %r13	# %r13 = &rowptr[nrows]  (sentinel)

.Lrow_loop:				# %rdx walks &rowptr[i], i = 0 .. nrows-1
	cmp	%r13, %rdx		# all rows processed?
	je	.Ldone

	mov	(%rdx), %r10		# k = rowptr[i]   (index of first nonzero)
	mov	8(%rdx), %r11		# e = rowptr[i+1] (one past last nonzero)
	add	$8, %rdx		# advance to next row's rowptr entry

	xorpd	%xmm0, %xmm0		# acc = 0.0

.Lk_loop:				# inner loop over nonzeros of row i
	cmp	%r11, %r10		# k >= e ?
	jae	.Lrow_store

	mov	(%rcx,%r10,8), %rax	# c = col[k]
	movsd	(%r9,%rax,8), %xmm1	# t = x[c]
	mulsd	(%r8,%r10,8), %xmm1	# t = t * val[k]
	addsd	%xmm1, %xmm0		# acc += t
	add	$8, %r10		# ++k
	jmp	.Lk_loop

.Lrow_store:
	movsd	%xmm0, (%rbx)		# y[i] = acc
	add	$8, %rbx		# advance output cursor
	jmp	.Lrow_loop

.Ldone:
	pop	%r13
	pop	%rbx
	ret
	.size	spmv, .-spmv
