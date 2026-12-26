# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product, scalar loop (VEX-encoded scalar doubles).
# No AVX-512, no external calls.

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	# System V args:
	#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
	#   r8 = val, r9 = x, 8(%rsp) = y (7th arg)
	movq	8(%rsp), %r10		# r10 = y

	# rdi: remaining rows; rdx: points at rowptr[i]; r10: points at y[i]
.Lrow_loop:
	testq	%rdi, %rdi
	je	.Ldone

	# k (rax)    = rowptr[i]
	# end (rsi)  = rowptr[i+1]
	movq	(%rdx), %rax
	movq	8(%rdx), %rsi

	# sum (xmm0) = 0.0
	vxorps	%xmm0, %xmm0, %xmm0

.Lnz_loop:
	cmpq	%rsi, %rax
	jae	.Lrow_end

	# r11 = col[k]
	movq	(%rcx,%rax,8), %r11
	# xmm1 = x[col[k]]
	vmovsd	(%r9,%r11,8), %xmm1
	# xmm1 = val[k] * x[col[k]]
	vmulsd	(%r8,%rax,8), %xmm1, %xmm1
	# sum += xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Lnz_loop

.Lrow_end:
	# y[i] = sum (always written; initial contents undefined)
	vmovsd	%xmm0, (%r10)

	addq	$8, %rdx
	addq	$8, %r10
	decq	%rdi
	jmp	.Lrow_loop

.Ldone:
	ret
	.size	spmv, .-spmv
