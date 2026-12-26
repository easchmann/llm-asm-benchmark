	.text
	.globl	spmv
	.type	spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
#   rdi = nrows        (counted down to zero)
#   rsi = ncols        (unused, reused to hold rowptr[i+1])
#   rdx = rowptr       (advances 8 bytes per row, points at rowptr[i])
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y        (7th argument, loaded into r10)
#
#   rax = k (current nonzero position)
#   rsi = end = rowptr[i+1]
#   r11 = col[k]
#   xmm0 = row sum, xmm1 = temporary
#
# Only caller-saved registers are used; the stack is not modified.

spmv:
	movq	8(%rsp), %r10		# r10 -> y
	testq	%rdi, %rdi
	jle	.Ldone
.Lrow_loop:
	movq	(%rdx), %rax		# k = rowptr[i]
	movq	8(%rdx), %rsi		# end = rowptr[i+1]
	xorpd	%xmm0, %xmm0		# sum = 0.0
	jmp	.Lcheck
.Linner_loop:
	movq	(%rcx,%rax,8), %r11	# r11 = col[k]
	movsd	(%r9,%r11,8), %xmm1	# xmm1 = x[col[k]]
	mulsd	(%r8,%rax,8), %xmm1	# xmm1 *= val[k]
	addsd	%xmm1, %xmm0		# sum += val[k] * x[col[k]]
	addq	$1, %rax		# k++
.Lcheck:
	cmpq	%rsi, %rax
	jl	.Linner_loop		# while k < end
	movsd	%xmm0, (%r10)		# y[i] = sum  (0.0 for empty rows)
	addq	$8, %rdx		# advance to rowptr[i+1]
	addq	$8, %r10		# advance to y[i+1]
	subq	$1, %rdi
	jg	.Lrow_loop		# while more rows
.Ldone:
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
