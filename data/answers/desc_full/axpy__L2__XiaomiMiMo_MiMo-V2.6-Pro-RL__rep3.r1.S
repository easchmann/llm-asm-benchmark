/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *   y[i] = y[i] + a * x[i],  i = 0 .. n-1
 *
 * System V AMD64 ABI:
 *   %rdi = n (long), %xmm0 = a (double), %rsi = x, %rdx = y
 *
 * Implementation:
 *   - broadcast 'a' into a 256-bit register without touching memory:
 *       vmovddup (AVX) gives xmm1 = [a a]; vinsertf128 copies it into the
 *       upper half, giving ymm1 = xmm1 = [a a a a].
 *   - main loop: 4 doubles / iteration (256-bit unaligned load/store).
 *   - tail: one 2-element (128-bit) step, then one scalar step.
 *   - x and y may be arbitrarily aligned; only unaligned forms are used.
 *   - only argument / caller-saved registers are used (%rdi,%rsi,%rdx,%xmm0-2),
 *     so this is a leaf function with no stack usage and no calls.
 *   - vzeroupper before returning keeps the caller's legacy-SSE paths happy.
 *
 * Only AVX (and SSE2-prefixed scalar work) is used: no AVX2, no AVX-512.
 */

	.text
	.p2align 4
	.globl	axpy
	.type	axpy, @function

axpy:
	/* %ymm1 = %xmm1 = [a a a a]  (no spill, no memory operand) */
	vmovddup	%xmm0, %xmm1
	vinsertf128	$1, %xmm1, %ymm1, %ymm1

	/* ---- main loop: 4 doubles per iteration ---- */
	cmpq	$4, %rdi
	jl	.Ltail

	.p2align 4
.Lb4:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.Lb4

	/* ---- tail: %rdi is now 0..3 ---- */
.Ltail:
	cmpq	$2, %rdi
	jl	.Lb1

	vmovupd	(%rsi), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddpd	(%rdx), %xmm2, %xmm2
	vmovupd	%xmm2, (%rdx)

	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2, %rdi

.Lb1:
	testq	%rdi, %rdi
	jle	.Ldone

	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2		/* %xmm0 still holds a */
	vaddsd	(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
