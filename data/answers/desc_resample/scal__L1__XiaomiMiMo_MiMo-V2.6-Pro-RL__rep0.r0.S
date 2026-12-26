/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n = %rdi,  a = %xmm0,  x = %rsi
 * Computes x[i] = a * x[i] for i = 0 .. n-1  (in place).
 *
 * Vectorized with 4 doubles per iteration (AVX), scalar tail for the
 * remaining 0..3 elements.  Only caller-saved registers are used, so no
 * prologue/epilogue saving is required, and the function calls nobody.
 */
	.text
	.globl scal
	.type scal, @function
	.p2align 4
scal:
	vbroadcastsd	%xmm0, %ymm4		# ymm4 = (a, a, a, a)

	movq	%rdi, %rcx
	andq	$3, %rcx			# rcx = n % 4   (tail count)
	shrq	$2, %rdi			# rdi = n / 4   (vector blocks)
	je	.Ltail				# fewer than 4 elements?

	.p2align 4
.Lloop4:
	vmovups	(%rsi), %ymm0			# unaligned load of 4 doubles
	vmulpd	%ymm4, %ymm0, %ymm0		# scale
	vmovups	%ymm0, (%rsi)			# unaligned store back
	addq	$32, %rsi
	decq	%rdi
	jnz	.Lloop4

.Ltail:
	testq	%rcx, %rcx
	jz	.Ldone

	.p2align 4
.Lloop1:
	vmulsd	(%rsi), %xmm4, %xmm0		# scalar multiply with a
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lloop1

.Ldone:
	vzeroupper				# avoid AVX/SSE transition penalties
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
