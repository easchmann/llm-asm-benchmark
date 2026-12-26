# jacobi1d - 3-point Jacobi stencil over tsteps iterations.
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64, GNU assembler, AT&T syntax.
# tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx.
#
# Each iteration performs two half-steps:
#   half-step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
#   half-step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
# The two pointers are swapped after every half-step, so after the even
# number 2*tsteps of half-steps they are back to their original values
# and both A and B contain the final data. Elements 0 and n-1 are never
# written.
#
# Only caller-saved registers are used; nothing is spilled to the stack.

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	add	%rdi, %rdi		# %rdi = 2 * tsteps half-steps
	lea	-1(%rsi), %r9		# %r9 = n - 1 (end of the interior range)
	lea	-2(%rsi), %r8		# %r8 = n - 2 (interior element count)
	and	$-4, %r8		# largest multiple of 4 <= n-2
	add	$1, %r8			# %r8 = 1 + ((n-2) & -4), end of vector part
	vmovapd	.Lthree(%rip), %ymm2	# %ymm2 = {3.0, 3.0, 3.0, 3.0}

.Lstep:
	# ---- vector part: i = 1, 5, 9, ... while i < %r8 ----
	mov	$1, %rax
	cmp	%r8, %rax
	jae	.Lscalar
.Lvec:
	# load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
	vmovupd	-8(%rdx,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)	# dst[i .. i+3]
	add	$4, %rax
	cmp	%r8, %rax
	jb	.Lvec

	# ---- scalar part: i while i < n - 1 ----
.Lscalar:
	mov	%r8, %r10
	cmp	%r9, %r10
	jae	.Lendstep
.Lsc:
	vmovsd	-8(%rdx,%r10,8), %xmm0
	vaddsd	(%rdx,%r10,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%r10,8), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%r10,8)
	add	$1, %r10
	cmp	%r9, %r10
	jb	.Lsc

.Lendstep:
	xchg	%rdx, %rcx		# swap source and destination
	dec	%rdi
	jnz	.Lstep

	vzeroupper
	ret
	.size	jacobi1d, . - jacobi1d

	.section .rodata.cst32, "aM", @progbits, 32
	.align 32
.Lthree:
	.double 3.0, 3.0, 3.0, 3.0
