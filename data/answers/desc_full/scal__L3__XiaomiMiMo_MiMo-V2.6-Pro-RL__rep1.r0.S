/*
 * void scal(long n, double a, double *x);
 *
 * x[i] *= a for i = 0 .. n-1, done in place.
 *
 * System V AMD64 ABI entry state:
 *   %rdi  = n   (number of doubles in x, n >= 1)
 *   %xmm0 = a   (scale factor)
 *   %rsi  = x   (pointer to n doubles; written to in place)
 *
 * Vectorized with AVX (256-bit packed doubles) plus an SSE2-style
 * scalar tail of at most 3 elements.  Unaligned accesses are used, so
 * x may have any alignment.  No other function is called, no AVX-512
 * and no FMA is used (runs on any AVX-capable x86-64 CPU).
 */

	.text
	.globl	scal
	.type	scal, @function
	.p2align 4
scal:
	/* Broadcast the scalar a into all four lanes of ymm1.
	   %xmm0 keeps the original value a for the scalar tail. */
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = [a, a, a, a]

	movq	%rdi, %rcx			# rcx = n
	shrq	$2, %rcx			# rcx = n / 4  (ZF set if 0)
	jz	.Ltail				# fewer than 4 elements

	.p2align 4
.Lloop_vec:
	vmovupd	(%rsi), %ymm2			# load 4 doubles (any alignment)
	vmulpd	%ymm1, %ymm2, %ymm2		# multiply all four by a
	vmovupd	%ymm2, (%rsi)			# store back
	addq	$32, %rsi			# x += 4
	decq	%rcx
	jnz	.Lloop_vec

	/* Remaining n & 3 elements, 0..3 of them. */
.Ltail:
	andq	$3, %rdi			# rdi = n % 4
	jz	.Ldone

	.p2align 4
.Lloop_scalar:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2		# %xmm0 still holds a
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi			# x += 1
	decq	%rdi
	jnz	.Lloop_scalar

.Ldone:
	vzeroupper				# clean the upper YMM halves
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
