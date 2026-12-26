	.text
	.p2align 4
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	leaq	-1(%rsi), %r14		# r14 = n - 1 (scalar column limit)
	movq	%rsi, %r13
	salq	$3, %r13		# r13 = 8*n (row stride in bytes)
	addq	%rdi, %rdi		# rdi = 2*tsteps half-steps
	vbroadcastsd .LC0(%rip), %ymm15	# ymm15 = 0.2 in all lanes

.Lhalfstep:
	leaq	(%rdx,%r13), %r10	# r10 = source row i   (row 1)
	movq	%rdx, %rbx		# rbx = source row i-1 (row 0)
	leaq	(%rdx,%r13,2), %r12	# r12 = source row i+1 (row 2)
	leaq	(%rcx,%r13), %r11	# r11 = destination row i

	leaq	-2(%rsi), %r8		# r8 = n-2 rows left to process
	movq	%r8, %rax
	andq	$-4, %rax
	addq	$1, %rax		# rax = 1 + ((n-2) & -4): vector column limit

.Lrow:
	movq	$1, %r9			# j = 1
	cmpq	%rax, %r9
	jge	.Lscalar

	.p2align 4
.Lvec:
	vmovupd	(%r10,%r9,8), %ymm0	# centre
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0	# left
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0	# right
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0	# up
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0	# down
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvec

.Lscalar:
	cmpq	%r14, %r9
	jge	.Lnextrow
.Lscal:
	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)
	addq	$1, %r9
	cmpq	%r14, %r9
	jl	.Lscal

.Lnextrow:
	addq	%r13, %r10
	addq	%r13, %rbx
	addq	%r13, %r12
	addq	%r13, %r11
	subq	$1, %r8
	jnz	.Lrow

	xchgq	%rdx, %rcx		# swap source and destination
	subq	$1, %rdi
	jnz	.Lhalfstep

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section .rodata
	.p2align 3
.LC0:
	.double	0.2

	.section .note.GNU-stack,"",@progbits
