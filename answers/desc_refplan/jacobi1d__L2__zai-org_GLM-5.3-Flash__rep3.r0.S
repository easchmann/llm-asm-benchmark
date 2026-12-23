# jacobi1d - 3-point Jacobi stencil over tsteps iterations.
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64, GNU assembler, AT&T syntax.
# tsteps in rdi, n in rsi, A in rdx, B in rcx.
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
	add	rdi, rdi		# rdi = 2 * tsteps half-steps
	lea	r9, [rsi - 1]		# r9 = n - 1 (end of the interior range)
	lea	r8, [rsi - 2]		# r8 = n - 2 (interior element count)
	and	r8, -4			# largest multiple of 4 <= n-2
	add	r8, 1			# r8 = 1 + ((n-2) & ~4... == -4), end of vector part
	vmovapd	ymm2, [rip + .Lthree]	# ymm2 = {3.0, 3.0, 3.0, 3.0}

.Lstep:
	# ---- vector part: i = 1, 5, 9, ... while i < r8 ----
	mov	rax, 1
	cmp	rax, r8
	jae	.Lscalar
.Lvec:
	# load src[i-1 .. i+2], src[i .. i+3], src[i+1 .. i+4]
	vmovupd	ymm0, [rdx + rax*8 - 8]
	vaddpd	ymm0, ymm0, [rdx + rax*8]
	vaddpd	ymm0, ymm0, [rdx + rax*8 + 8]
	vdivpd	ymm0, ymm0, ymm2
	vmovupd	[rcx + rax*8], ymm0	# dst[i .. i+3]
	add	rax, 4
	cmp	rax, r8
	jb	.Lvec

	# ---- scalar part: i while i < n - 1 ----
.Lscalar:
	mov	r10, r8
	cmp	r10, r9
	jae	.Lendstep
.Lsc:
	vmovsd	xmm0, [rdx + r10*8 - 8]
	vaddsd	xmm0, xmm0, [rdx + r10*8]
	vaddsd	xmm0, xmm0, [rdx + r10*8 + 8]
	vdivsd	xmm0, xmm0, xmm2
	vmovsd	[rcx + r10*8], xmm0
	add	r10, 1
	cmp	r10, r9
	jb	.Lsc

.Lendstep:
	xchg	rdx, rcx		# swap source and destination
	dec	rdi
	jnz	.Lstep

	vzeroupper
	ret
	.size	jacobi1d, . - jacobi1d

	.section .rodata.cst32, "aM", @progbits, 32
	.align 32
.Lthree:
	.double 3.0, 3.0, 3.0, 3.0
