# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product, scalar double arithmetic (VEX encoded).

	.text
	.globl spmv
spmv:
	# System V: rdi=nrows, rsi=ncols (unused), rdx=rowptr, rcx=col,
	#           r8=val, r9=x, y at 8(%rsp)
	movq	8(%rsp), %r10		# r10 = y

.Lrow_loop:
	testq	%rdi, %rdi
	je	.Ldone
	movq	(%rdx), %rax		# rax = k = rowptr[i]
	movq	8(%rdx), %rsi		# rsi = end = rowptr[i+1]
	vpxor	%xmm0, %xmm0, %xmm0	# xmm0 = 0.0 (row sum)

.Lnz_loop:
	cmpq	%rsi, %rax
	jae	.Lrow_done		# while (k < end)
	movq	(%rcx,%rax,8), %r11	# r11 = col[k]
	vmovsd	(%r9,%r11,8), %xmm1	# xmm1 = x[col[k]]
	vmulsd	(%r8,%rax,8), %xmm1, %xmm1  # xmm1 = val[k] * x[col[k]]
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 += product
	incq	%rax
	jmp	.Lnz_loop

.Lrow_done:
	vmovsd	%xmm0, (%r10)		# y[i] = sum (0.0 for empty rows)
	addq	$8, %rdx		# advance rowptr index
	addq	$8, %r10		# advance y index
	decq	%rdi
	jmp	.Lrow_loop

.Ldone:
	ret
