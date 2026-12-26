	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Replicate alpha in all four lanes of ymm0.
	vunpcklpd	%xmm0, %xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	# Byte strides between successive matrix rows.
	movq	%rdi, %r8
	shlq	$3, %r8			# r8  = m * 8
	movq	%rsi, %r9
	shlq	$3, %r9			# r9  = n * 8

	xorl	%r12d, %r12d		# r12 = i

.Lrow_loop:
	# r10 = &B[i*n]
	movq	%r12, %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %r10

	# rbx = &B[(i+1)*n]
	leaq	(%r10,%r9), %rbx

	# r11 = &A[(i+1)*m + i]
	leaq	1(%r12), %rax
	imulq	%rdi, %rax
	addq	%r12, %rax
	leaq	(%rdx,%rax,8), %r11

	xorl	%r13d, %r13d		# r13 = j

.Lvector_test:
	movq	%rsi, %rax
	subq	%r13, %rax
	cmpq	$4, %rax
	jl	.Lscalar_test

	# Process four consecutive columns, preserving increasing k order.
	vmovupd	(%r10,%r13,8), %ymm1
	movq	%r11, %r15		# Walking A pointer
	leaq	(%rbx,%r13,8), %rax	# Walking B pointer
	leaq	1(%r12), %r14		# k = i + 1

	cmpq	%rdi, %r14
	jge	.Lvector_scale

.Lvector_k_loop:
	vbroadcastsd	(%r15), %ymm2
	vmovupd	(%rax), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	%r8, %r15
	addq	%r9, %rax
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Lvector_k_loop

.Lvector_scale:
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10,%r13,8)

	addq	$4, %r13
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%rsi, %r13
	jge	.Lrow_done

	# Scalar tail, or the entire row when n < 4.
	vmovsd	(%r10,%r13,8), %xmm1
	movq	%r11, %r15
	leaq	(%rbx,%r13,8), %rax
	leaq	1(%r12), %r14

	cmpq	%rdi, %r14
	jge	.Lscalar_scale

.Lscalar_k_loop:
	vmovsd	(%r15), %xmm2
	vmulsd	(%rax), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	addq	%r8, %r15
	addq	%r9, %rax
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Lscalar_k_loop

.Lscalar_scale:
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10,%r13,8)

	incq	%r13
	jmp	.Lscalar_test

.Lrow_done:
	incq	%r12
	cmpq	%rdi, %r12
	jl	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
