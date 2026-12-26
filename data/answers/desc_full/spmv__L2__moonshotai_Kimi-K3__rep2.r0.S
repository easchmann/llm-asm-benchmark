# spmv.S -- CSR sparse matrix-vector multiply: y = M x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 ABI argument registers:
#   rdi = nrows
#   rsi = ncols (not needed)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y is the 7th argument, passed on the stack at 8(%rsp) on entry.

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r10		# r10 = y (7th argument, on stack)
	pushq	%rbx			# save callee-saved scratch register

	testq	%rdi, %rdi
	jle	.Ldone			# nothing to do if nrows <= 0

	xorl	%eax, %eax		# i = 0
.Lrow:
	movq	(%rdx,%rax,8), %rsi	# j   = rowptr[i]
	movq	8(%rdx,%rax,8), %r11	# end = rowptr[i+1]
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0.0
	cmpq	%r11, %rsi
	jge	.Lstore			# empty row -> y[i] = 0.0
.Linner:
	movq	(%rcx,%rsi,8), %rbx	# c = col[j]
	vmovsd	(%r8,%rsi,8), %xmm1	# v = val[j]
	vmulsd	(%r9,%rbx,8), %xmm1, %xmm1	# v = v * x[c]
	vaddsd	%xmm1, %xmm0, %xmm0	# sum += v
	incq	%rsi			# j++
	cmpq	%r11, %rsi
	jl	.Linner			# while (j < end)
.Lstore:
	vmovsd	%xmm0, (%r10,%rax,8)	# y[i] = sum
	incq	%rax			# i++
	cmpq	%rdi, %rax
	jl	.Lrow			# while (i < nrows)
.Ldone:
	popq	%rbx			# restore callee-saved register
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
