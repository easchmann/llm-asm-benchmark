	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Runs 2*tsteps half-steps: each half-step computes the interior of the
# destination array as 0.2 * (centre + left + right + down + up) of the
# source array, then source/destination are swapped (initial source = A,
# destination = B).
#
# Register use:
#   rdi   half-steps remaining
#   rsi   n
#   rdx   current source base
#   rcx   current destination base
#   rax   vector loop bound: 1 + ((n - 2) & -4)
#   r13   n - 1 (scalar column bound and row bound)
#   r8    i (row index)
#   r9    j (column index)
#   rbx   source row i-1
#   r10   source row i
#   r12   source row i+1
#   r11   destination row i
#   ymm15 0.2 broadcast to all lanes
#   ymm0/xmm0 accumulator

jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	vbroadcastsd	.LC0(%rip), %ymm15	# ymm15 = {0.2, 0.2, 0.2, 0.2}

	addq	%rdi, %rdi			# rdi = 2 * tsteps half-steps
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	addq	$1, %rax			# rax = 1 + ((n - 2) & -4)
	leaq	-1(%rsi), %r13			# r13 = n - 1

.Lhalfstep:
	# Point at source row 1, its neighbours (rows 0 and 2), dest row 1.
	movq	%rdx, %rbx			# source row i-1 (row 0)
	leaq	(%rdx,%rsi,8), %r10		# source row i   (row 1)
	leaq	(%r10,%rsi,8), %r12		# source row i+1 (row 2)
	leaq	(%rcx,%rsi,8), %r11		# destination row i (row 1)
	movl	$1, %r8d			# i = 1

.Lrow:
	movl	$1, %r9d			# j = 1
	cmpq	%rax, %r9
	jge	.Lscalar_entry			# no full 4-wide group

	# Vector part: 4 columns per iteration.
.Lvec:
	vmovupd	(%r10,%r9,8), %ymm0		# centre  A[i][j]
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0	# + left  A[i][j-1]
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0	# + right A[i][j+1]
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0	# + down  A[i+1][j]
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0	# + up    A[i-1][j]
	vmulpd	%ymm15, %ymm0, %ymm0		# * 0.2
	vmovupd	%ymm0, (%r11,%r9,8)		# store destination row
	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvec

.Lscalar_entry:
	cmpq	%r13, %r9
	jge	.Lrowdone

	# Scalar part: remaining columns, j < n - 1.
.Lscalar:
	vmovsd	(%r10,%r9,8), %xmm0		# centre
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0	# + left
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0	# + right
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0	# + down
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0	# + up
	vmulsd	%xmm15, %xmm0, %xmm0		# * 0.2
	vmovsd	%xmm0, (%r11,%r9,8)
	addq	$1, %r9
	cmpq	%r13, %r9
	jl	.Lscalar

.Lrowdone:
	# Advance all row pointers by one row (8*n bytes).
	leaq	(%r10,%rsi,8), %r10
	leaq	(%rbx,%rsi,8), %rbx
	leaq	(%r12,%rsi,8), %r12
	leaq	(%r11,%rsi,8), %r11
	addq	$1, %r8				# i++
	cmpq	%r13, %r8
	jl	.Lrow				# while i < n - 1

	xchgq	%rdx, %rcx			# swap source and destination
	subq	$1, %rdi
	jne	.Lhalfstep

	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata.cst8,"aM",@progbits,8
	.align	8
.LC0:
	.double	0.2
	.section	.note.GNU-stack,"",@progbits
