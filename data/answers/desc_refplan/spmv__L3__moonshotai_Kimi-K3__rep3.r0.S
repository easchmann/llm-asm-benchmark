# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V x86-64: rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#                  r8 = val, r9 = x, y at 8(%rsp)
# Only caller-saved registers are used; the stack is not modified.

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r10		# r10 = y (7th argument)
	testq	%rdi, %rdi
	jle	.Ldone			# nothing to do if nrows <= 0

	.p2align 4
.Lrow:
	movq	(%rdx), %rax		# rax = k = rowptr[i]
	movq	8(%rdx), %rsi		# rsi = end = rowptr[i+1]
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0.0
	cmpq	%rsi, %rax
	jge	.Lstore			# empty row: store 0.0

	.p2align 4
.Linner:
	movq	(%rcx,%rax,8), %r11	# r11 = col[k]
	vmovsd	(%r8,%rax,8), %xmm1	# xmm1 = val[k]
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# sum += val[k] * x[col[k]]
	incq	%rax			# k++
	cmpq	%rsi, %rax
	jl	.Linner

.Lstore:
	vmovsd	%xmm0, (%r10)		# y[i] = sum
	addq	$8, %rdx		# advance rowptr pointer
	addq	$8, %r10		# advance y pointer
	decq	%rdi
	jnz	.Lrow

.Ldone:
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
