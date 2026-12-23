	.text
	.globl	atax
	.type	atax, @function
atax:
	# Set every element of y to zero.
	xorpd	%xmm0, %xmm0
	xorl	%eax, %eax
.Lzero_y:
	movsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lzero_y

	# r10 is the remaining row count. rdx points to the current row of A,
	# and r9 points to the current element of tmp.
	movq	%rdi, %r10

.Lrow_loop:
	# Compute tmp[i] = sum_j A[i][j] * x[j].
	xorpd	%xmm0, %xmm0
	xorl	%eax, %eax
.Ldot_loop:
	movsd	(%rdx,%rax,8), %xmm1
	mulsd	(%rcx,%rax,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Ldot_loop

	movsd	%xmm0, (%r9)

	# Compute y[j] += A[i][j] * tmp[i] for every column j.
	xorl	%eax, %eax
.Lupdate_loop:
	movsd	(%r8,%rax,8), %xmm2
	movsd	(%rdx,%rax,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r8,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lupdate_loop

	# Advance to the next row and its corresponding tmp element.
	leaq	(%rdx,%rsi,8), %rdx
	addq	$8, %r9
	decq	%r10
	jnz	.Lrow_loop

	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
