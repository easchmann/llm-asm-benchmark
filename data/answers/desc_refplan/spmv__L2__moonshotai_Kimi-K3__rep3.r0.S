	.text
	.globl	spmv
	.type	spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V: rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#           r8 = val, r9 = x, y is on the stack at 8(%rsp).
#
# Register use:
#   rdi : remaining row count (counts down to 0)
#   rdx : current &rowptr[i]    (advances by 8 each row)
#   r10 : current &y[i]         (advances by 8 each row)
#   rax : k, current nonzero index
#   rsi : end = rowptr[i+1]     (ncols is not needed otherwise)
#   r11 : col[k]
#   xmm0: row sum
#   xmm1: temporary
# Only caller-saved registers are used; no stack frame is needed.

spmv:
	movq	8(%rsp), %r10		# load y (7th argument)

.Lrow_loop:
	movq	(%rdx), %rax		# k   = rowptr[i]
	movq	8(%rdx), %rsi		# end = rowptr[i+1]
	xorpd	%xmm0, %xmm0		# sum = 0.0

	cmpq	%rsi, %rax
	jge	.Lrow_done		# empty row: sum stays 0.0

.Lnz_loop:
	movq	(%rcx,%rax,8), %r11	# r11 = col[k]
	movsd	(%r8,%rax,8), %xmm1	# xmm1 = val[k]
	mulsd	(%r9,%r11,8), %xmm1	# xmm1 = val[k] * x[col[k]]
	addsd	%xmm1, %xmm0		# sum += ...
	incq	%rax			# k++
	cmpq	%rsi, %rax
	jl	.Lnz_loop		# while (k < end)

.Lrow_done:
	movsd	%xmm0, (%r10)		# y[i] = sum
	addq	$8, %rdx		# advance to next row
	addq	$8, %r10
	decq	%rdi
	jg	.Lrow_loop		# while (rows remain)

	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
