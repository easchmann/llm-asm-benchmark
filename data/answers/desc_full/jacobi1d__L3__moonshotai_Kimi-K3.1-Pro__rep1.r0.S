	.section	.rodata
	.p2align	3
.LC_three:
	.double	3.0

	.text
	.p2align	4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# Arguments:
	#   rdi = tsteps, rsi = n, rdx = A, rcx = B
	testq	%rdi, %rdi
	jle	.Ldone

	movsd	.LC_three(%rip), %xmm1
	leaq	-1(%rsi), %r8		# Exclusive loop bound: n - 1

.Ltime_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	movl	$1, %eax
.Lb_loop:
	movsd	-8(%rdx,%rax,8), %xmm0
	addsd	(%rdx,%rax,8), %xmm0
	addsd	8(%rdx,%rax,8), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, (%rcx,%rax,8)

	incq	%rax
	cmpq	%r8, %rax
	jb	.Lb_loop

	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	movl	$1, %eax
.La_loop:
	movsd	-8(%rcx,%rax,8), %xmm0
	addsd	(%rcx,%rax,8), %xmm0
	addsd	8(%rcx,%rax,8), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdx,%rax,8)

	incq	%rax
	cmpq	%r8, %rax
	jb	.La_loop

	decq	%rdi
	jne	.Ltime_loop

.Ldone:
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
