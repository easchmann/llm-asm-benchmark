	.file	"spmv.S"
	.text
	.globl	spmv
	.type	spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V arguments:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,      8(%rsp) = y
#
# Only caller-saved registers are used; the stack frame is untouched
# apart from the read of the 7th argument.
spmv:
	movq	8(%rsp), %r10		# r10 = y
	testq	%rdi, %rdi		# (nrows >= 1 by contract, but be safe)
	jle	.Lreturn

.Lrow:
	movq	(%rdx), %rax		# rax = k = rowptr[i]
	movq	8(%rdx), %rsi		# rsi = end = rowptr[i+1]
	xorpd	%xmm0, %xmm0		# sum = 0.0

.Lnnz:
	cmpq	%rsi, %rax		# while (k < end)
	jge	.Lrowend
	movq	(%rcx,%rax,8), %r11	# r11 = col[k]
	movsd	(%r8,%rax,8), %xmm1	# xmm1 = val[k]
	mulsd	(%r9,%r11,8), %xmm1	# xmm1 = val[k] * x[col[k]]
	addsd	%xmm1, %xmm0		# sum += ...
	incq	%rax			# k++
	jmp	.Lnnz

.Lrowend:
	movsd	%xmm0, (%r10)		# y[i] = sum  (also 0.0 for empty rows)
	addq	$8, %rdx		# advance rowptr pointer
	addq	$8, %r10		# advance y pointer
	decq	%rdi			# remaining rows
	jg	.Lrow

.Lreturn:
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
