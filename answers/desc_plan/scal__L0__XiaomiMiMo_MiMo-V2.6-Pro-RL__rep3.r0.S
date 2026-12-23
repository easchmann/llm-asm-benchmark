/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  rdi = n, xmm0 = a, rsi = x.
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 *
 * Implementation: AVX2 256-bit loop (4 doubles/iter) over the complete
 * groups of 4, then a 128-bit step (2 doubles) and one scalar step for the
 * remaining 0..3 elements.  All accesses are unaligned forms inside
 * [x, x+8*n).  Plain mulpd/mulsd is used (not FMA) so signed zeros, inf and
 * NaN behave exactly like the C loop.  No calls, no stack, no callee-saved
 * registers.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	# rdi = n (counter), rsi = x (cursor), xmm0 = a
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = [a a a a]

	# ---- vector loop: 4 doubles (256-bit) per iteration ----------
.Lvec4:
	cmpq	$4, %rdi			# at least 4 elements left?
	jl	.Ltail
	vmovupd	(%rsi), %ymm2			# load x[i .. i+3]
	vmulpd	%ymm2, %ymm1, %ymm2		# ymm2 = a * x[i .. i+3]
	vmovupd	%ymm2, (%rsi)			# store back in place
	addq	$32, %rsi			# stride: 4 doubles
	subq	$4, %rdi
	jmp	.Lvec4

	# ---- tail: at most 3 elements left ---------------------------
.Ltail:
	cmpq	$2, %rdi			# 2 or 3 left?
	jl	.Lscalar
	vmovupd	(%rsi), %xmm3			# load 2 doubles
						# (xmm1 = low half of the
						#  broadcast = [a a])
	vmulpd	%xmm3, %xmm1, %xmm3		# xmm3 = a * x[i .. i+1]
	vmovupd	%xmm3, (%rsi)			# store back in place
	addq	$16, %rsi			# stride: 2 doubles
	subq	$2, %rdi

.Lscalar:
	testq	%rdi, %rdi			# one element left?
	jz	.Ldone
	vmovsd	(%rsi), %xmm3			# load 1 double
	vmulsd	%xmm3, %xmm0, %xmm3		# xmm3 = a * x[i]
	vmovsd	%xmm3, (%rsi)			# store back in place

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal
