# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i] for i in [0, n)
#
# System V AMD64: n -> RDI, a -> XMM0, x -> RSI, y -> RDX
# GNU assembler, AT&T syntax. AVX only (no AVX-512).

	.text
	.globl axpy
axpy:
	# RCX = number of full 4-double blocks, R9 = n & 3 (tail count)
	movq	%rdi, %rcx
	shrq	$2, %rcx		# RCX = n / 4
	andl	$3, %edi		# R9 = n mod 4 (in EDI, zero-extends to RDI)
	movq	%rdi, %r9

	# YMM1 = broadcast of a in all 64-bit lanes; XMM0 keeps scalar a
	vbroadcastsd %xmm0, %ymm1

	# Vector loop: 4 doubles per iteration
	testq	%rcx, %rcx
	jz	2f
1:	vmovupd	(%rsi), %ymm2		# load x[i..i+3]
	vmulpd	%ymm1, %ymm2, %ymm2	# x * a
	vmovupd	(%rdx), %ymm3		# load y[i..i+3]
	vaddpd	%ymm2, %ymm3, %ymm3	# y + a*x
	vmovupd	%ymm3, (%rdx)		# store back in place
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	1b

	# Scalar tail: remaining 0..3 doubles
2:	testq	%r9, %r9
	jz	3f
	vmulsd	%xmm0, %xmm0, %xmm0	# (no-op, keeps semantics clear; a already scalar)
4:	vmovsd	(%rsi), %xmm2		# load x[i]
	vmulsd	%xmm0, %xmm2, %xmm2	# x * a
	vaddsd	(%rdx), %xmm2, %xmm2	# y + x*a
	vmovsd	%xmm2, (%rdx)		# store back
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r9
	jnz	4b

3:	vzeroupper
	ret
