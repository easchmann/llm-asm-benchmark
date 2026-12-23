	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12

	# Keep all four vector lanes, and the scalar low lane, equal to alpha.
	vbroadcastsd	%xmm0, %ymm0

	movq	%rsi, %r12
	andq	$-4, %r12		# r12 = n rounded down to a multiple of 4

	xorl	%r9d, %r9d		# i = 0
	movq	%rcx, %r8		# r8 = &B[i][0]

.Lrow_loop:
	# k = i + 1, r10 = &B[k][0], rax = &A[k][i].
	leaq	1(%r9), %r11
	leaq	(%r8,%rsi,8), %r10

	leaq	1(%r9), %rax
	imulq	%rdi, %rax
	addq	%r9, %rax
	leaq	(%rdx,%rax,8), %rax

.Lk_test:
	cmpq	%rdi, %r11
	jge	.Lscale_row

	vbroadcastsd	(%rax), %ymm2
	xorl	%ebx, %ebx		# j = 0

.Lk_vector_test:
	cmpq	%r12, %rbx
	jge	.Lk_scalar_test

	vmovupd	(%r10,%rbx,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%r8,%rbx,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	jmp	.Lk_vector_test

.Lk_scalar_test:
	cmpq	%rsi, %rbx
	jge	.Lnext_k

	vmovsd	(%r10,%rbx,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%r8,%rbx,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)

	incq	%rbx
	jmp	.Lk_scalar_test

.Lnext_k:
	incq	%r11
	leaq	(%rax,%rdi,8), %rax	# Advance by m doubles in A.
	leaq	(%r10,%rsi,8), %r10	# Advance one row in B.
	jmp	.Lk_test

.Lscale_row:
	xorl	%ebx, %ebx		# j = 0

.Lscale_vector_test:
	cmpq	%r12, %rbx
	jge	.Lscale_scalar_test

	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	jmp	.Lscale_vector_test

.Lscale_scalar_test:
	cmpq	%rsi, %rbx
	jge	.Lnext_row

	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)

	incq	%rbx
	jmp	.Lscale_scalar_test

.Lnext_row:
	incq	%r9
	leaq	(%r8,%rsi,8), %r8
	cmpq	%rdi, %r9
	jl	.Lrow_loop

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
