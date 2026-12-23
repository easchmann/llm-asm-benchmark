	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	addq	%rdi, %rdi			# rdi = 2 * tsteps half-steps
	vbroadcastsd	.LC0(%rip), %ymm15	# ymm15 = 0.2 in all four lanes

.Louter:					# rdx = source, rcx = destination
	leaq	(%rdx,%rsi,8), %r10		# r10 = source row i   (row 1)
	movq	%rdx, %rbx			# rbx = source row i-1 (row 0)
	leaq	(%r10,%rsi,8), %r12		# r12 = source row i+1 (row 2)
	leaq	(%rcx,%rsi,8), %r11		# r11 = dest   row i   (row 1)
	movl	$1, %r8d			# i = 1

.Lrow:
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	incq	%rax				# rax = 1 + ((n-2) & -4): vector end
	movl	$1, %r9d			# j = 1
	cmpq	%rax, %r9
	jge	.Lscalar

.Lvec:						# 4 columns at a time
	vmovupd	(%r10,%r9,8), %ymm0		# centre   A[i][j]
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0	# + left   A[i][j-1]
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0	# + right  A[i][j+1]
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0	# + down   A[i+1][j]
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0	# + up     A[i-1][j]
	vmulpd	%ymm15, %ymm0, %ymm0		# * 0.2
	vmovupd	%ymm0, (%r11,%r9,8)		# dest[i][j]
	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvec

.Lscalar:
	leaq	-1(%rsi), %rax			# rax = n - 1
	cmpq	%rax, %r9
	jge	.Lrowdone
.Lscal:						# remaining columns, one at a time
	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)
	incq	%r9
	cmpq	%rax, %r9
	jl	.Lscal

.Lrowdone:
	leaq	(%r10,%rsi,8), %r10		# advance all row pointers by one row
	leaq	(%rbx,%rsi,8), %rbx
	leaq	(%r12,%rsi,8), %r12
	leaq	(%r11,%rsi,8), %r11
	incq	%r8
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r8			# while i < n - 1
	jl	.Lrow

	movq	%rdx, %rax			# swap source and destination
	movq	%rcx, %rdx
	movq	%rax, %rcx
	decq	%rdi
	jnz	.Louter

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align 8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
