	.text
	.globl	spmv
	.type	spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, y on stack at 8(%rsp)
spmv:
	movq	8(%rsp), %r10		# r10 = y
.Lrow_loop:
	testq	%rdi, %rdi
	jle	.Ldone			# no rows left: return
	movq	(%rdx), %rax		# rax = k = rowptr[i]
	movq	8(%rdx), %rsi		# rsi = end = rowptr[i+1]
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0.0
.Linner_loop:
	cmpq	%rsi, %rax
	jge	.Linner_done		# k >= end: row finished (also handles empty rows)
	movq	(%rcx,%rax,8), %r11	# r11 = col[k]
	vmovsd	(%r8,%rax,8), %xmm1	# xmm1 = val[k]
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1 # xmm1 = val[k] * x[col[k]]
	vaddsd	%xmm1, %xmm0, %xmm0	# sum += val[k] * x[col[k]]
	addq	$1, %rax		# k++
	jmp	.Linner_loop
.Linner_done:
	vmovsd	%xmm0, (%r10)		# y[i] = sum (always written)
	addq	$8, %rdx		# advance rowptr pointer
	addq	$8, %r10		# advance y pointer
	subq	$1, %rdi		# one row fewer
	jmp	.Lrow_loop
.Ldone:
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
