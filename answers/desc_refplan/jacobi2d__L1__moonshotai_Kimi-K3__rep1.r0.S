	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Implemented as 2*tsteps half-steps.  Each half-step computes the
# interior of the destination array from the source array with
#   dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1]
#                     + src[i+1][j] + src[i-1][j])
# and then the source/destination pointers are swapped.
#
# Register use inside the loops:
#   rdi  = remaining half-steps (starts at 2*tsteps)
#   rsi  = n
#   rdx  = current source base, rcx = current destination base
#   r8   = row index i (1 .. n-2)
#   r9   = column index j
#   r10  = &src[i][0], rbx = &src[i-1][0], r12 = &src[i+1][0]
#   r11  = &dst[i][0]
#   rax  = vector bound 1+((n-2)&-4) / scalar bound n-1 / scratch
#   ymm15 (xmm15) = 0.2 broadcast

jacobi2d:
	pushq	%rbx
	pushq	%r12
	addq	%rdi, %rdi			# rdi = 2 * tsteps half-steps
	vbroadcastsd .LC0(%rip), %ymm15		# ymm15 = 0.2 in all four lanes

.Lhalfstep:
	# set up the four row pointers for row i = 1 (offset 8*n per row)
	leaq	(%rdx,%rsi,8), %r10		# r10 = &src[1][0]  (row i)
	movq	%rdx, %rbx			# rbx = &src[0][0]  (row i-1)
	leaq	(%rdx,%rsi,8), %r12
	leaq	(%r12,%rsi,8), %r12		# r12 = &src[2][0]  (row i+1)
	leaq	(%rcx,%rsi,8), %r11		# r11 = &dst[1][0]  (row i)
	movq	$1, %r8				# i = 1

.Lrow:
	# rax = 1 + ((n - 2) & -4): end of the vector part of the row
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	addq	$1, %rax
	movq	$1, %r9				# j = 1

.Lvec:
	cmpq	%rax, %r9			# while (j < vector bound)
	jge	.Lvecend
	vmovupd	(%r10,%r9,8), %ymm0		# centre  src[i][j]
	vmovupd	-8(%r10,%r9,8), %ymm1		# left    src[i][j-1]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r10,%r9,8), %ymm1		# right   src[i][j+1]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r12,%r9,8), %ymm1		# down    src[i+1][j]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rbx,%r9,8), %ymm1		# up      src[i-1][j]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0		# * 0.2
	vmovupd	%ymm0, (%r11,%r9,8)		# dst[i][j]
	addq	$4, %r9
	jmp	.Lvec
.Lvecend:

	leaq	-1(%rsi), %rax			# rax = n - 1 (scalar bound)
.Lscalar:
	cmpq	%rax, %r9			# while (j < n - 1)
	jge	.Lscalarend
	vmovsd	(%r10,%r9,8), %xmm0		# centre  src[i][j]
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0	# + left
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0	# + right
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0	# + down
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0	# + up
	vmulsd	%xmm15, %xmm0, %xmm0		# * 0.2
	vmovsd	%xmm0, (%r11,%r9,8)		# dst[i][j]
	addq	$1, %r9
	jmp	.Lscalar
.Lscalarend:

	# advance all four row pointers by one row (8*n bytes)
	leaq	(%r10,%rsi,8), %r10
	leaq	(%rbx,%rsi,8), %rbx
	leaq	(%r12,%rsi,8), %r12
	leaq	(%r11,%rsi,8), %r11
	incq	%r8
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r8				# while (i < n - 1)
	jl	.Lrow

	# swap source and destination for the next half-step
	movq	%rdx, %rax
	movq	%rcx, %rdx
	movq	%rax, %rcx

	subq	$1, %rdi
	jne	.Lhalfstep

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
