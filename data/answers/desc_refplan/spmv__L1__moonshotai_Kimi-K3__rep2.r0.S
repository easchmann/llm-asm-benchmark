	.text
	.globl	spmv
	.type	spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, y at 8(%rsp)
spmv:
	movq	8(%rsp), %r10		# r10 = y (7th argument, on stack)
.Lrow_loop:
	testq	%rdi, %rdi
	jle	.Ldone
	movq	(%rdx), %rax		# rax = k = rowptr[i]
	movq	8(%rdx), %rsi		# rsi = end = rowptr[i+1]
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0.0
.Lnz_loop:
	cmpq	%rsi, %rax		# while (k < end)
	jge	.Lrow_done
	movq	(%rcx,%rax,8), %r11	# r11 = col[k]
	vmovsd	(%r8,%rax,8), %xmm1	# xmm1 = val[k]
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1 # xmm1 = val[k] * x[col[k]]
	vaddsd	%xmm1, %xmm0, %xmm0	# sum += product
	addq	$1, %rax
	jmp	.Lnz_loop
.Lrow_done:
	vmovsd	%xmm0, (%r10)		# y[i] = sum (always written, even if row empty)
	addq	$8, %rdx		# advance rowptr pointer
	addq	$8, %r10		# advance y pointer
	subq	$1, %rdi		# one fewer row to do
	jmp	.Lrow_loop
.Ldone:
	ret
	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
