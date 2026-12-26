	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save the arguments in their working registers.
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	movq	%rdi, %rbx
	shlq	$3, %rbx		# rbx = 8*m, A row stride
	movq	%rsi, %rbp
	shlq	$3, %rbp		# rbp = 8*n, B row stride

	# Replicate alpha into all four lanes of ymm7.
	vunpcklpd	%xmm0, %xmm0, %xmm7
	vinsertf128	$1, %xmm7, %ymm7, %ymm7

	xorl	%edi, %edi		# i = 0
	movq	%r15, %r8		# r8 = &B[0,0]
	leaq	(%r14,%rbx), %r9	# r9 = &A[1,0]

.Lrow_loop:
	movq	%r12, %rcx
	subq	%rdi, %rcx
	decq	%rcx			# rcx = m-i-1 reduction terms
	xorl	%esi, %esi		# j = 0

.Lvector_test:
	leaq	4(%rsi), %rax
	cmpq	%r13, %rax
	jg	.Lscalar_test

	# Accumulate four adjacent columns of output row i.
	vmovupd	(%r8,%rsi,8), %ymm0
	movq	%r9, %r10		# r10 = &A[i+1,i]
	leaq	(%r8,%rbp), %r11	# r11 = &B[i+1,0]
	movq	%rcx, %rdx
	testq	%rdx, %rdx
	jz	.Lvector_finish

.Lvector_reduce:
	vbroadcastsd	(%r10), %ymm2
	vmovupd	(%r11,%rsi,8), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	%rbx, %r10		# Next row of A, same column
	addq	%rbp, %r11		# Next row of B
	decq	%rdx
	jnz	.Lvector_reduce

.Lvector_finish:
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rsi,8)
	addq	$4, %rsi
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%r13, %rsi
	jge	.Lrow_done

	# Accumulate one scalar output column.
	vmovsd	(%r8,%rsi,8), %xmm0
	movq	%r9, %r10
	leaq	(%r8,%rbp), %r11
	movq	%rcx, %rdx
	testq	%rdx, %rdx
	jz	.Lscalar_finish

.Lscalar_reduce:
	vmovsd	(%r10), %xmm2
	vmovsd	(%r11,%rsi,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%rbx, %r10
	addq	%rbp, %r11
	decq	%rdx
	jnz	.Lscalar_reduce

.Lscalar_finish:
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rsi,8)
	incq	%rsi
	jmp	.Lscalar_test

.Lrow_done:
	incq	%rdi
	addq	%rbp, %r8		# Advance to B[i+1,0]
	leaq	8(%r9,%rbx), %r9	# Advance A start by m+1 elements
	cmpq	%r12, %rdi
	jl	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
