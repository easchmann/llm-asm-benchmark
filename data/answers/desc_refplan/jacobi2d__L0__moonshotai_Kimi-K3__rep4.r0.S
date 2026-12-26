	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step consists of two identical stencil half-steps:
#   B (interior) = 0.2 * (5-point stencil of A)
#   A (interior) = 0.2 * (5-point stencil of B)
# We therefore run 2*tsteps half-steps, treating rdx as the source and
# rcx as the destination of the current half-step, swapping them after
# each one.  Border rows/columns are never written.

jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12

	vbroadcastsd	.LC0(%rip), %ymm15	# ymm15 = 0.2 broadcast
	addq	%rdi, %rdi		# rdi = 2 * tsteps (half-step count)
	leaq	(,%rsi,8), %rbp		# rbp = 8 * n (row stride in bytes)

.Lhalfstep:
	# Row pointers for i = 1: row i, row i-1, row i+1, dest row i
	leaq	(%rdx,%rbp), %r10	# r10 = src  + 8n  (row i)
	movq	%rdx, %rbx		# rbx = src        (row i-1)
	leaq	(%rdx,%rbp,2), %r12	# r12 = src  + 16n (row i+1)
	leaq	(%rcx,%rbp), %r11	# r11 = dst  + 8n  (row i)
	leaq	-2(%rsi), %r8		# r8 = n - 2 interior rows

.Lrow:
	# rax = end of vector part: 1 + ((n - 2) & -4)
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	addq	$1, %rax
	movq	$1, %r9			# j = 1

.Lvec:
	cmpq	%rax, %r9
	jge	.Lscalstart
	vmovupd	(%r10,%r9,8), %ymm0	# centre
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0	# + left
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0	# + right
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0	# + row i+1
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0	# + row i-1
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)
	addq	$4, %r9
	jmp	.Lvec

.Lscalstart:
	leaq	-1(%rsi), %rax		# scalar bound = n - 1
.Lscal:
	cmpq	%rax, %r9
	jge	.Lrowend
	vmovsd	(%r10,%r9,8), %xmm0	# centre
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0	# + left
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0	# + right
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0	# + row i+1
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0	# + row i-1
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)
	addq	$1, %r9
	jmp	.Lscal

.Lrowend:
	addq	%rbp, %r10
	addq	%rbp, %r11
	addq	%rbp, %rbx
	addq	%rbp, %r12
	subq	$1, %r8
	jne	.Lrow

	xchgq	%rdx, %rcx		# swap source and destination
	subq	$1, %rdi
	jne	.Lhalfstep

	popq	%r12
	popq	%rbx
	popq	%rbp
	vzeroupper
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align 8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
