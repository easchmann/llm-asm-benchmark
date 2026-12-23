	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	vbroadcastsd	.LC0(%rip), %ymm15	# ymm15 = 0.2 in all four lanes
	addq	%rdi, %rdi			# rdi = 2 * tsteps half-steps

.Lhalfstep:
	# row pointers for i = 1
	movq	%rdx, %rbx			# src row i-1 (row 0)
	leaq	(%rdx,%rsi,8), %r10		# src row i   (row 1)
	leaq	(%r10,%rsi,8), %r12		# src row i+1 (row 2)
	leaq	(%rcx,%rsi,8), %r11		# dst row i   (row 1)
	movl	$1, %r8d			# i = 1

.Lrowloop:
	# rax = vector end column = 1 + ((n - 2) & -4)
	movq	%rsi, %rax
	subq	$2, %rax
	andq	$-4, %rax
	addq	$1, %rax
	movl	$1, %r9d			# j = 1

.Lvectest:
	cmpq	%rax, %r9
	jge	.Lscalinit
	vmovupd	(%r10,%r9,8), %ymm0		# center   A[i][j]
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0	# left     A[i][j-1]
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0	# right    A[i][j+1]
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0	# down     A[i+1][j]
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0	# up       A[i-1][j]
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)
	addq	$4, %r9
	jmp	.Lvectest

.Lscalinit:
	leaq	-1(%rsi), %rax			# scalar end column = n - 1
.Lscaltest:
	cmpq	%rax, %r9
	jge	.Lrowdone
	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)
	addq	$1, %r9
	jmp	.Lscaltest

.Lrowdone:
	# advance all four row pointers by one row (8*n bytes)
	leaq	(%r10,%rsi,8), %r10
	leaq	(%r11,%rsi,8), %r11
	leaq	(%rbx,%rsi,8), %rbx
	leaq	(%r12,%rsi,8), %r12
	addq	$1, %r8
	leaq	1(%r8), %r9			# continue while i+1 < n  (i < n-1)
	cmpq	%rsi, %r9
	jl	.Lrowloop

	xchgq	%rdx, %rcx			# swap source and destination
	subq	$1, %rdi
	jne	.Lhalfstep

	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align 8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
