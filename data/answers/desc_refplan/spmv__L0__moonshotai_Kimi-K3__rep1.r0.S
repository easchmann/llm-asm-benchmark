	.text
	.globl	spmv
	.type	spmv, @function

	# void spmv(long nrows,      %rdi
	#           long ncols,      %rsi
	#           const long *rowptr, %rdx
	#           const long *col,    %rcx
	#           const double *val,  %r8
	#           const double *x,    %r9
	#           double *y)          8(%rsp) on entry

spmv:
	movq	8(%rsp), %r10		# r10 = y (7th argument, passed on stack)
	testq	%rdi, %rdi
	jz	.Ldone			# nothing to do if nrows <= 0 (nrows >= 1 per spec)

.Lrow_loop:
	movq	(%rdx), %rax		# rax = k  = rowptr[i]
	movq	8(%rdx), %rsi		# rsi = end = rowptr[i+1]
	vxorpd	%xmm0, %xmm0, %xmm0	# s = 0.0
	cmpq	%rsi, %rax
	jge	.Lrow_done		# empty row: skip inner loop, store 0.0

.Linner_loop:
	movq	(%rcx,%rax,8), %r11		# r11 = col[k]
	vmovsd	(%r8,%rax,8), %xmm1		# xmm1 = val[k]
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1	# xmm1 = val[k] * x[col[k]]
	vaddsd	%xmm1, %xmm0, %xmm0		# s += val[k] * x[col[k]]
	incq	%rax				# k++
	cmpq	%rsi, %rax
	jl	.Linner_loop			# while (k < end)

.Lrow_done:
	vmovsd	%xmm0, (%r10)		# y[i] = s
	addq	$8, %rdx		# advance rowptr pointer
	addq	$8, %r10		# advance y pointer
	decq	%rdi
	jnz	.Lrow_loop		# while (--nrows != 0)

.Ldone:
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
