	.text
	.globl	spmv
	.type	spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V ABI:
#   rdi = nrows
#   rsi = ncols   (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y   (7th argument, passed on the stack)

spmv:
	movq	8(%rsp), %r10		# r10 = y
	pushq	%rbx
	testq	%rdi, %rdi
	jle	.Ldone			# nothing to do if nrows <= 0

	xorl	%eax, %eax		# rax = i = 0
	movq	(%rdx), %r11		# r11 = start = rowptr[0]

.Lrow_loop:
	movq	8(%rdx,%rax,8), %rsi	# rsi = end = rowptr[i+1]

	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0.0

	cmpq	%rsi, %r11
	jge	.Lstore			# empty row (start >= end)

.Linner_loop:
	movq	(%rcx,%r11,8), %rbx	# rbx = col[k]
	movsd	(%r8,%r11,8), %xmm1	# xmm1 = val[k]
	mulsd	(%r9,%rbx,8), %xmm1	# xmm1 = val[k] * x[col[k]]
	addsd	%xmm1, %xmm0		# sum += val[k] * x[col[k]]
	incq	%r11			# k++
	cmpq	%rsi, %r11
	jl	.Linner_loop

.Lstore:
	movsd	%xmm0, (%r10,%rax,8)	# y[i] = sum
	incq	%rax			# i++
	cmpq	%rdi, %rax
	jge	.Ldone
	movq	%rsi, %r11		# next start = end  (r11 == rsi already)
	jmp	.Lrow_loop

.Ldone:
	popq	%rbx
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
