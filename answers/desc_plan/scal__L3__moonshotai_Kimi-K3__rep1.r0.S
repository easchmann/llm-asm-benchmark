	.text
	.globl	scal
	.type	scal, @function

# void scal(long n, double a, double *x)
#   rdi = n,  xmm0 = a,  rsi = x
# Multiplies every element x[0..n-1] by a, in place.
# Register use (all caller-saved, no stack frame):
#   rax  = remaining element counter (drives all loop bounds)
#   rdx  = 8-element block counter (phase A only)
#   rsi  = running pointer to next unprocessed element
#   ymm0 = {a,a,a,a} broadcast (xmm0's low double also holds a for scalar use)
#   ymm1, ymm2 = vector data temporaries
#   xmm1 = scalar data temporary

scal:
	movq	%rdi, %rax		# rax = remaining elements
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = {a, a, a, a}

	# Phase A: main loop, 8 elements (64 bytes) per iteration,
	# two independent 256-bit lanes to hide vmulpd latency.
	cmpq	$8, %rax
	jl	.LphaseB		# signed: skip if rax < 8
	movq	%rax, %rdx
	shrq	$3, %rdx		# rdx = floor(n/8) blocks
.Lloop8:
	vmovupd	(%rsi), %ymm1
	vmovupd	32(%rsi), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm1, (%rsi)
	vmovupd	%ymm2, 32(%rsi)
	addq	$64, %rsi		# advance 8 elements
	decq	%rdx
	jnz	.Lloop8
	andq	$7, %rax		# remaining = n % 8  (0..7)

	# Phase B: one 4-element (32-byte) vector step, executed at most once.
.LphaseB:
	cmpq	$4, %rax
	jl	.Ltail
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi		# advance 4 elements
	subq	$4, %rax		# rax now 0..3

	# Phase C: scalar tail, 0..3 elements, 8 bytes per iteration.
.Ltail:
	testq	%rax, %rax
	jle	.Ldone
.Lloop1:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi		# advance 1 element
	decq	%rax
	jnz	.Lloop1

.Ldone:
	vzeroupper			# 256-bit regs used: avoid AVX/SSE penalty
	ret
	.size	scal, .-scal
