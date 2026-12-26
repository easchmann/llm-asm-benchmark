	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# r14 = row stride of B in bytes, r15 = row stride of A in bytes
	movq	%rsi, %r14
	shlq	$3, %r14
	movq	%rdi, %r15
	shlq	$3, %r15

	# r12 = &B[i,0], r13 = &A[i,i], r8 = i
	movq	%rcx, %r12
	movq	%rdx, %r13
	xorl	%r8d, %r8d

	# Keep four copies of alpha for vector multiplication.
	vbroadcastsd	%xmm0, %ymm15

.Lrow_begin:
	xorl	%r9d, %r9d		# j = 0
	movq	%rsi, %rdx
	andq	$-4, %rdx		# end of four-column vector portion

.Lvector_test:
	cmpq	%rdx, %r9
	jae	.Lscalar_test

	# rbx = &B[i,j]
	leaq	(%r12,%r9,8), %rbx
	vmovupd	(%rbx), %ymm0

	# r10 = m - i - 1, the number of contributing rows.
	movq	%rdi, %r10
	subq	%r8, %r10
	decq	%r10
	testq	%r10, %r10
	jz	.Lvector_scale

	# r11 = &A[i+1,i], rax = &B[i+1,j]
	leaq	(%r13,%r15), %r11
	leaq	(%rbx,%r14), %rax

.Lvector_k_loop:
	vbroadcastsd	(%r11), %ymm1
	vmulpd	(%rax), %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	%r15, %r11		# next row of A, same column
	addq	%r14, %rax		# next row of B, same columns
	decq	%r10
	jnz	.Lvector_k_loop

.Lvector_scale:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx)
	addq	$4, %r9
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%rsi, %r9
	jae	.Lrow_done

	# rbx = &B[i,j]
	leaq	(%r12,%r9,8), %rbx
	vmovsd	(%rbx), %xmm0

	movq	%rdi, %r10
	subq	%r8, %r10
	decq	%r10
	testq	%r10, %r10
	jz	.Lscalar_scale

	leaq	(%r13,%r15), %r11
	leaq	(%rbx,%r14), %rax

.Lscalar_k_loop:
	vmovsd	(%r11), %xmm1
	vmulsd	(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	%r15, %r11
	addq	%r14, %rax
	decq	%r10
	jnz	.Lscalar_k_loop

.Lscalar_scale:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx)
	incq	%r9
	jmp	.Lscalar_test

.Lrow_done:
	incq	%r8
	addq	%r14, %r12		# advance to B row i+1
	leaq	8(%r13,%r15), %r13	# advance A diagonal by m+1 elements
	cmpq	%rdi, %r8
	jne	.Lrow_begin

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
