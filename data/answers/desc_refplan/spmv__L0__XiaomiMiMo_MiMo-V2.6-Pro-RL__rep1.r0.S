	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	# Arguments: nrows=rdi, ncols=rsi(unused), rowptr=rdx, col=rcx,
	# val=r8, x=r9, y is the 7th argument on the stack at 8(%rsp).
	movq	8(%rsp), %r10		# r10 = y (output pointer)

.Lrow:
	testq	%rdi, %rdi
	jle	.Ldone			# all rows processed

	movq	(%rdx), %rax		# rax = k = rowptr[i]
	movq	8(%rdx), %rsi		# rsi = end = rowptr[i+1]
	subq	%rax, %rsi		# rsi = number of nonzeros in row i
	vxorpd	%xmm0, %xmm0, %xmm0	# s = 0.0 (always written, even for empty rows)

	testq	%rsi, %rsi
	jle	.Lstore			# empty row: y[i] = 0.0

.Lnnz:
	movq	(%rcx,%rax,8), %r11	# r11 = col[k]
	vmovsd	(%r8,%rax,8), %xmm1	# xmm1 = val[k]
	incq	%rax			# k++
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1	# xmm1 = val[k] * x[col[k]]
	vaddsd	%xmm1, %xmm0, %xmm0	# s += val[k] * x[col[k]]
	decq	%rsi
	jnz	.Lnnz

.Lstore:
	vmovsd	%xmm0, (%r10)		# y[i] = s
	addq	$8, %rdx		# next rowptr entry (points at rowptr[i+1])
	addq	$8, %r10		# next y element
	decq	%rdi			# nrows--
	jmp	.Lrow

.Ldone:
	ret

	.size	spmv, .-spmv
	.section .note.GNU-stack,"",@progbits
