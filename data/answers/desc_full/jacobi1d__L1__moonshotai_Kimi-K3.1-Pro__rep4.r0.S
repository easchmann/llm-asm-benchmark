	.section .rodata
	.p2align 3
.Lthree:
	.double 3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movsd	.Lthree(%rip), %xmm3
	leaq	-1(%rsi), %r8		# r8 = n - 1 (exclusive loop bound)

.Ltime_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	movq	$1, %rax
.Lcompute_b:
	movsd	-8(%rdx,%rax,8), %xmm0
	addsd	(%rdx,%rax,8), %xmm0
	addsd	8(%rdx,%rax,8), %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, (%rcx,%rax,8)

	incq	%rax
	cmpq	%r8, %rax
	jl	.Lcompute_b

	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	movq	$1, %rax
.Lcompute_a:
	movsd	-8(%rcx,%rax,8), %xmm0
	addsd	(%rcx,%rax,8), %xmm0
	addsd	8(%rcx,%rax,8), %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, (%rdx,%rax,8)

	incq	%rax
	cmpq	%r8, %rax
	jl	.Lcompute_a

	decq	%rdi
	jne	.Ltime_loop

	ret
	.size	jacobi1d, .-jacobi1d

	.section .note.GNU-stack,"",@progbits
