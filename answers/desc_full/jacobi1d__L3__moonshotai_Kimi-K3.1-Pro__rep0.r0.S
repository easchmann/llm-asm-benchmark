	.section	.rodata
	.p2align	3
.LC0:
	.double	3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movsd	.LC0(%rip), %xmm3	# xmm3 = 3.0
	leaq	-1(%rsi), %r9		# stop when i == n-1

.Ltime_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3, 1 <= i <= n-2
	movl	$1, %eax
.Lupdate_b:
	movsd	-8(%rdx,%rax,8), %xmm0
	addsd	(%rdx,%rax,8), %xmm0
	addsd	8(%rdx,%rax,8), %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, (%rcx,%rax,8)

	incq	%rax
	cmpq	%r9, %rax
	jl	.Lupdate_b

	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3, 1 <= i <= n-2
	movl	$1, %eax
.Lupdate_a:
	movsd	-8(%rcx,%rax,8), %xmm0
	addsd	(%rcx,%rax,8), %xmm0
	addsd	8(%rcx,%rax,8), %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, (%rdx,%rax,8)

	incq	%rax
	cmpq	%r9, %rax
	jl	.Lupdate_a

	decq	%rdi
	jnz	.Ltime_loop

	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
