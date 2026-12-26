	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
# void jacobi1d(long tsteps /*rdi*/, long n /*rsi*/,
#               double *A /*rdx*/, double *B /*rcx*/)
jacobi1d:
	add	%rdi, %rdi		# rdi = 2 * tsteps = number of half-steps
	mov	%rsi, %r8
	sub	$2, %r8
	and	$-4, %r8
	add	$1, %r8			# r8 = 1 + ((n - 2) & -4): end of vector part
	lea	-1(%rsi), %r9		# r9 = n - 1: end of interior
	vbroadcastsd	three(%rip), %ymm2	# ymm2 = {3.0, 3.0, 3.0, 3.0}

	# Each half-step: read from rdx, write to rcx, then swap.
halfstep:
	mov	$1, %eax		# i = 1
	cmp	%r8, %rax
	jge	scalar
vector:
	vmovupd	-8(%rdx,%rax,8), %ymm0	# src[i-1 .. i+2]
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0	# + src[i .. i+3]
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0	# + src[i+1 .. i+4]
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)	# dst[i .. i+3]
	add	$4, %rax
	cmp	%r8, %rax
	jl	vector
scalar:
	cmp	%r9, %rax
	jge	swap
rest:
	vmovsd	-8(%rdx,%rax,8), %xmm0	# src[i-1]
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0	# + src[i]
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0	# + src[i+1]
	vdivsd	%xmm2, %xmm0, %xmm0	# xmm2 low lane is 3.0
	vmovsd	%xmm0, (%rcx,%rax,8)	# dst[i]
	add	$1, %rax
	cmp	%r9, %rax
	jl	rest
swap:
	mov	%rdx, %rax		# exchange source and destination
	mov	%rcx, %rdx
	mov	%rax, %rcx
	sub	$1, %rdi
	jg	halfstep

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.align 8
three:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
