	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	# Load y, the seventh argument, from the stack.
	movq	8(%rsp), %r10

.Lrow_loop:
	# rax = k = rowptr[i], rsi = end = rowptr[i + 1].
	movq	(%rdx), %rax
	movq	8(%rdx), %rsi

	# sum = 0.0
	vxorpd	%xmm0, %xmm0, %xmm0

.Lnonzero_loop:
	cmpq	%rsi, %rax
	jge	.Lrow_done

	# r11 = col[k]
	movq	(%rcx,%rax,8), %r11

	# sum += val[k] * x[col[k]]
	vmovsd	(%r8,%rax,8), %xmm1
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rax
	jmp	.Lnonzero_loop

.Lrow_done:
	# This also stores zero for an empty row.
	vmovsd	%xmm0, (%r10)

	addq	$8, %rdx
	addq	$8, %r10
	decq	%rdi
	jne	.Lrow_loop

	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
