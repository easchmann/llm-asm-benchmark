/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI argument mapping:
 *      %rdi  = n   (long)
 *      %xmm0 = a   (double)
 *      %rsi  = x   (double *)
 *
 * Computes in place:  x[i] = a * x[i]   for i = 0 .. n-1
 *
 * Implementation notes:
 *   - Only SSE2 (baseline for x86-64) is used, so the code runs on every
 *     64-bit Linux CPU; no CPUID checks are needed.
 *   - Uses %xmm0 broadcast to (a,a) and multiplies 2 doubles per mulpd,
 *     unrolled 4x over 8-wide blocks, with a pair loop and a scalar tail.
 *   - movupd/movsd are used (no alignment assumption on x).
 *   - No callee-saved registers are touched and no calls are made.
 */

	.text
	.p2align 4
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi			/* n <= 0: nothing to do        */
	jle	.Ldone

	unpcklpd %xmm0, %xmm0			/* %xmm0 = (a, a)               */

	movq	%rdi, %rdx
	andq	$1, %rdx			/* %rdx = n & 1 (odd tail flag) */
	shrq	$1, %rdi			/* %rdi = n / 2  (pairs)        */
	je	.Ltail				/* n == 1 -> scalar only        */

	movq	%rdi, %rax
	shrq	$2, %rax			/* %rax = # of 8-element blocks */
	andq	$3, %rdi			/* leftover pairs (0..3)        */
	testq	%rax, %rax
	je	.Lpairs

	.p2align 4
.Lblock8:
	movupd	(%rsi),   %xmm1
	movupd	16(%rsi), %xmm2
	movupd	32(%rsi), %xmm3
	movupd	48(%rsi), %xmm4
	mulpd	%xmm0, %xmm1
	mulpd	%xmm0, %xmm2
	mulpd	%xmm0, %xmm3
	mulpd	%xmm0, %xmm4
	movupd	%xmm1, (%rsi)
	movupd	%xmm2, 16(%rsi)
	movupd	%xmm3, 32(%rsi)
	movupd	%xmm4, 48(%rsi)
	addq	$64, %rsi
	decq	%rax
	jnz	.Lblock8

.Lpairs:
	testq	%rdi, %rdi
	je	.Ltail

	.p2align 4
.Lpair:
	movupd	(%rsi), %xmm1
	mulpd	%xmm0, %xmm1
	movupd	%xmm1, (%rsi)
	addq	$16, %rsi
	decq	%rdi
	jnz	.Lpair

.Ltail:
	testq	%rdx, %rdx
	je	.Ldone
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rsi)

.Ldone:
	ret
	.size	scal, .-scal

	.section .note.GNU-stack,"",@progbits
