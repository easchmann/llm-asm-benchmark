	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	# The seventh argument, y, is passed on the stack.
	movq	8(%rsp), %r10

	testq	%rdi, %rdi
	jle	.Lspmv_done

.Lrow_loop:
	# rax = k = rowptr[i], rsi = end = rowptr[i+1].
	movq	(%rdx), %rax
	movq	8(%rdx), %rsi

	# xmm0 = 0.0; this also handles empty rows correctly.
	vxorpd	%xmm0, %xmm0, %xmm0

	cmpq	%rsi, %rax
	jge	.Lstore_sum

.Lnonzero_loop:
	# xmm1 = val[k] * x[col[k]].
	movq	(%rcx,%rax,8), %r11
	vmovsd	(%r8,%rax,8), %xmm1
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lnonzero_loop

.Lstore_sum:
	vmovsd	%xmm0, (%r10)

	addq	$8, %rdx
	addq	$8, %r10
	decq	%rdi
	jne	.Lrow_loop

.Lspmv_done:
	vzeroupper
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
