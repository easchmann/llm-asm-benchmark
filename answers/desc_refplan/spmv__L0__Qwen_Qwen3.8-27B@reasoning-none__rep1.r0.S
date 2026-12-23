	.text
	.globl spmv
	.type spmv, @function
spmv:
	pushq	%rbp
	movq	%rsp, %rbp
	movq	%rdi, %r10		# nrows
	movq	%rdx, %r11		# rowptr
	movq	%rcx, %r12		# col
	movq	%r8,	%r13		# val
	movq	%r9,	%r14		# x
	movq	8(%rsp), %r15		# y (7th arg, on stack)

	xorq	%rax, %rax		# i = 0

.Lrow_loop:
	cmpq	%r10, %rax
	jge	.Ldone

	# k = rowptr[i]
	movq	(%r11,%rax,8), %rcx	# rcx = rowptr[i]
	# end = rowptr[i+1]
	movq	8(%r11,%rax,8), %rdx	# rdx = rowptr[i+1]

	# sum = 0.0
	pxor	%xmm0, %xmm0

.Linner_loop:
	cmpq	%rdx, %rcx
	jge	.Linner_done

	# col_k = col[k]
	movq	(%r12,%rcx,8), %r8	# r8 = col[k]
	# val_k = val[k]
	movsd	(%r13,%rcx,8), %xmm1
	# x_col = x[col_k]
	movsd	(%r14,%r8,8), %xmm2
	# sum += val_k * x_col
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	jmp	.Linner_loop

.Linner_done:
	# y[i] = sum
	movsd	%xmm0, (%r15,%rax,8)

	incq	%rax
	jmp	.Lrow_loop

.Ldone:
	popq	%rbp
	ret
	.size spmv, .-spmv
