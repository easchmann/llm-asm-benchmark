	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

# ---------------------------------------------------------------------------
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 arguments:
#	rdi = tsteps	(outer-loop countdown)
#	rsi = n		(repurposed: holds rem = (n-2) & 3 after setup)
#	rdx = A		(base pointer, never modified)
#	rcx = B		(base pointer, never modified)
#
# Other registers:
#	r8  = m    = n - 2	(interior element count, setup only)
#	r9  = vecs = (n-2) >> 2	(full 4-double vectors per pass)
#	r10 = source walking pointer
#	r11 = destination walking pointer
#	rax = inner-loop counter
#	ymm0..ymm3 = data, ymm4 = broadcast constant 3.0
#
# No callee-saved registers are used; the stack is untouched.
# One pass body (replicated twice per timestep via macro):
#	vector loop : vecs iterations, 4 doubles each, unaligned 256-bit AVX
#	scalar tail : rem (0..3) iterations, VEX-encoded scalar ops
# Only indices 1..n-2 are stored; loads span at most indices 0..n-1.
# C semantics preserved: add order (left+center)+right, true divide by 3.0.
# ---------------------------------------------------------------------------

.macro JACOBI_PASS SREG, DREG
	leaq	8(\SREG), %r10		# r10 = &S[1]
	leaq	8(\DREG), %r11		# r11 = &D[1]
	movq	%r9, %rax		# rax = vecs
	testq	%rax, %rax
	je	.Lscalar\@		# skip vector loop if none
.Lvec\@:
	vmovupd	-8(%r10), %ymm0		# S[i-1], S[i],   S[i+1], S[i+2]
	vmovupd	(%r10),   %ymm1		# S[i],   S[i+1], S[i+2], S[i+3]
	vmovupd	8(%r10),  %ymm2		# S[i+1], S[i+2], S[i+3], S[i+4]
	vaddpd	%ymm1, %ymm0, %ymm3	# (left + center)
	vaddpd	%ymm2, %ymm3, %ymm3	# (left + center) + right
	vdivpd	%ymm4, %ymm3, %ymm3	# / 3.0
	vmovupd	%ymm3, (%r11)		# D[i..i+3] = result
	addq	$32, %r10
	addq	$32, %r11
	subq	$1, %rax
	jne	.Lvec\@
.Lscalar\@:
	movq	%rsi, %rax		# rax = rem
	testq	%rax, %rax
	je	.Lpassdone\@		# skip tail if none
.Ltail\@:
	vmovsd	-8(%r10), %xmm0
	vaddsd	(%r10), %xmm0, %xmm0	# (left + center)
	vaddsd	8(%r10), %xmm0, %xmm0	# + right
	vdivsd	%xmm4, %xmm0, %xmm0	# / 3.0
	vmovsd	%xmm0, (%r11)		# D[i] = result
	addq	$8, %r10
	addq	$8, %r11
	subq	$1, %rax
	jne	.Ltail\@
.Lpassdone\@:
.endm

jacobi1d:
	testq	%rdi, %rdi
	jle	.Lret			# nothing to do if tsteps <= 0
	leaq	-2(%rsi), %r8		# m = n - 2
	movq	%r8, %r9
	shrq	$2, %r9			# vecs = m / 4
	movq	%r8, %rsi
	andq	$3, %rsi		# rem  = m % 4
	vbroadcastsd	.LC0(%rip), %ymm4	# all four lanes = 3.0

.Louter:
	JACOBI_PASS	%rdx, %rcx	# pass 1: B[1..n-2] = stencil(A)
	JACOBI_PASS	%rcx, %rdx	# pass 2: A[1..n-2] = stencil(B)
	subq	$1, %rdi
	jne	.Louter

	vzeroupper			# avoid AVX->SSE transition penalty
.Lret:
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata.cst8, "aM", @progbits, 8
	.align	8
.LC0:
	.double	3.0

	.section	.note.GNU-stack, "", @progbits
