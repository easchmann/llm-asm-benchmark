	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step is two identical half-steps (A->B, then B->A), so we run
# 2*tsteps half-steps, swapping the source/destination pointers after each.
#
# Register use:
#   rdi   half-steps remaining (2*tsteps)
#   rsi   n
#   rdx   source array        rcx   destination array
#   rbx   &src[i-1][0]        r10   &src[i][0]
#   r12   &src[i+1][0]        r11   &dst[i][0]
#   r8    row index i         r9    column index j
#   rax   vector loop end 1+((n-2)&-4), later scalar/row end n-1
#   ymm15 broadcast 0.2       ymm0/xmm0 accumulator

jacobi2d:
	pushq	%rbx
	pushq	%r12
	addq	%rdi, %rdi			# half-steps = 2 * tsteps
	vbroadcastsd .LC0(%rip), %ymm15		# ymm15 = 0.2 in all lanes

.Lhalf:
	movq	%rdx, %rbx			# rbx = &src[0][0]	(row i-1)
	leaq	(%rdx,%rsi,8), %r10		# r10 = &src[1][0]	(row i)
	leaq	(%r10,%rsi,8), %r12		# r12 = &src[2][0]	(row i+1)
	leaq	(%rcx,%rsi,8), %r11		# r11 = &dst[1][0]	(row i)
	movl	$1, %r8d			# i = 1  (n >= 3, >= 1 interior row)

.Lrow:
	# rax = 1 + ((n-2) & -4) : end of the vector part for this row
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	addq	$1, %rax
	movl	$1, %r9d			# j = 1
	cmpq	%rax, %r9
	jge	.Lscalar			# fewer than 4 interior columns
.Lvec:
	vmovupd	(%r10,%r9,8), %ymm0		# centre: src[i][j]
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0	# left:   src[i][j-1]
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0	# right:  src[i][j+1]
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0	# up:     src[i-1][j]
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0	# down:   src[i+1][j]
	vmulpd	%ymm15, %ymm0, %ymm0		# 0.2 * sum
	vmovupd	%ymm0, (%r11,%r9,8)		# dst[i][j] = ...
	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvec

.Lscalar:
	leaq	-1(%rsi), %rax			# rax = n-1 : end of interior
	cmpq	%rax, %r9
	jge	.Lnextrow
.Lscal:
	vmovsd	(%r10,%r9,8), %xmm0		# centre
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0	# left
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0	# right
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0	# up
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0	# down
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)
	addq	$1, %r9
	cmpq	%rax, %r9
	jl	.Lscal

.Lnextrow:					# rax still holds n-1 here
	leaq	(%rbx,%rsi,8), %rbx		# advance all row pointers by one row
	leaq	(%r10,%rsi,8), %r10
	leaq	(%r12,%rsi,8), %r12
	leaq	(%r11,%rsi,8), %r11
	addq	$1, %r8				# i++
	cmpq	%rax, %r8			# while (i < n-1)
	jl	.Lrow

	movq	%rdx, %rax			# swap source and destination
	movq	%rcx, %rdx
	movq	%rax, %rcx
	subq	$1, %rdi
	jne	.Lhalf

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
