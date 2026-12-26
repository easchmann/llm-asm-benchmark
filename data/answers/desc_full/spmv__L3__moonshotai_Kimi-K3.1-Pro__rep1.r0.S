	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	# Arguments:
	#   rdi = nrows
	#   rsi = ncols (unused)
	#   rdx = rowptr
	#   rcx = col
	#   r8  = val
	#   r9  = x
	#   8(%rsp) = y

	movq	8(%rsp), %r10		# r10 = y

	testq	%rdi, %rdi
	jle	.Ldone

	.p2align 4
.Lrow_loop:
	movq	(%rdx), %rax		# p = rowptr[i]
	movq	8(%rdx), %rsi		# row_end = rowptr[i + 1]
	xorpd	%xmm0, %xmm0		# sum = 0.0

	cmpq	%rsi, %rax
	jge	.Lstore_row		# also handles empty rows

	.p2align 4
.Lnonzero_loop:
	movq	(%rcx,%rax,8), %r11	# column index
	movsd	(%r8,%rax,8), %xmm1	# val[p]
	mulsd	(%r9,%r11,8), %xmm1	# val[p] * x[col[p]]
	addsd	%xmm1, %xmm0		# accumulate in CSR order

	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lnonzero_loop

.Lstore_row:
	movsd	%xmm0, (%r10)		# y[i] = sum
	addq	$8, %rdx		# advance rowptr
	addq	$8, %r10		# advance y
	decq	%rdi
	jnz	.Lrow_loop

.Ldone:
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
