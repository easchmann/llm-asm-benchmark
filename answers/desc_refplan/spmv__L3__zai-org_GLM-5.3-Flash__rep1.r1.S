# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# System V AMD64: nrows=%rdi, ncols=%rsi, rowptr=%rdx, col=%rcx,
#                 val=%r8, x=%r9, y=7th arg at 8(%rsp)
# GNU assembler, AT&T syntax. Scalar double arithmetic (VEX-encoded SSE2).

	.text
	.globl spmv
	.type  spmv, @function
spmv:
	# r10 = y
	movq	8(%rsp), %r10		# y (seventh argument, on stack)

.Lrow_loop:
	# rdi = remaining rows; when zero we are done
	testq	%rdi, %rdi
	je	.Ldone

	# k   = rowptr[i]   -> rax
	# end = rowptr[i+1] -> rsi
	movq	(%rdx), %rax
	movq	8(%rdx), %rsi

	# sum = 0.0 -> xmm0
	vpxor	%xmm0, %xmm0, %xmm0

	# when k is at or past end the row is empty: skip the inner loop
	cmpq	%rsi, %rax
	jge	.Lstore

.Lnz_loop:
	# r11 = col[k]
	movq	(%rcx,%rax,8), %r11
	# xmm1 = val[k]
	vmovsd	(%r8,%rax,8), %xmm1
	# xmm1 = val[k] * x[col[k]]
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1
	# sum += xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lnz_loop

.Lstore:
	# y[i] = sum (always written, also for empty rows where sum = 0.0)
	vmovsd	%xmm0, (%r10)

	# advance rowptr pointer and y pointer, decrement row count
	addq	$8, %rdx
	addq	$8, %r10
	decq	%rdi
	jmp	.Lrow_loop

.Ldone:
	ret
	.size	spmv, .-spmv
