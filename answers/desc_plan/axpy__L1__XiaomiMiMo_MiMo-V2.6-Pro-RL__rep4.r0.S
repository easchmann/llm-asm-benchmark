/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n ... rdi   (long, n >= 1)
 *   a ... xmm0  (double)
 *   x ... rsi   (const double *)
 *   y ... rdx   (double *, in/out)
 *
 * Computes y[i] = a * x[i] + y[i]  for i = 0 .. n-1,
 * as a separate mul followed by add (no FMA), so the IEEE-754 results match
 * the C expression exactly.
 *
 * Split of n:  n = 8*q + r  (q = n >> 3, r = n & 7)
 *   - main loop : q blocks of 8 doubles (2 x YMM), 64 bytes per iteration
 *   - tail      : r elements, decoded by bit tests of r
 *       bit 2 (value 4) -> one 4-double chunk (YMM)
 *       bit 1 (value 2) -> one 2-double chunk (XMM, packed)
 *       bit 0 (value 1) -> one   double chunk (scalar)
 *
 * Note: the chunk sizes come from the *value* of the bits (4, 2, 1),
 * tested largest-to-smallest, so each chunk is at most the number of
 * elements still left and nothing is read/written past index n-1.
 *
 * No callee-saved registers are used, no stack space is used, no function
 * is called.  All memory accesses use the unaligned forms (no alignment
 * of x or y is assumed).
 */

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	/* ymm0 = broadcast(a): all four 64-bit lanes hold a.
	   The low 128 bits (xmm0 lanes 0,1) also hold a, used by the tails. */
	vbroadcastsd	%xmm0, %ymm0

	/* q = n >> 3 (number of 8-element blocks), r = n & 7 (remainder) */
	movq	%rdi, %rcx
	shrq	$3, %rcx
	andq	$7, %rdi
	movq	%rdi, %r8

	testq	%rcx, %rcx
	jz	.Ltail

	.p2align 4
.Lloop:
	/* load 8 doubles of x (2 YMM groups) */
	vmovupd	(%rsi), %ymm1
	vmovupd	32(%rsi), %ymm2

	/* ymm = a * x  (operand order matches a * x[i]) */
	vmulpd	%ymm1, %ymm0, %ymm1
	vmulpd	%ymm2, %ymm0, %ymm2

	/* ymm = a*x + y  (operand order matches ... + y[i]) and store back */
	vaddpd	(%rdx), %ymm1, %ymm1
	vaddpd	32(%rdx), %ymm2, %ymm2
	vmovupd	%ymm1, (%rdx)
	vmovupd	%ymm2, 32(%rdx)

	addq	$64, %rsi
	addq	$64, %rdx
	decq	%rcx
	jnz	.Lloop

.Ltail:
	/* remainder = r8: test bits with values 4, 2, 1 (chunk sizes) */
	testl	$4, %r8d
	jz	.Ltail2

	/* 4 doubles: one YMM group */
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	(%rdx), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx

.Ltail2:
	testl	$2, %r8d
	jz	.Ltail1

	/* 2 doubles: one XMM group (packed) */
	vmovupd	(%rsi), %xmm1
	vmulpd	%xmm1, %xmm0, %xmm1
	vaddpd	(%rdx), %xmm1, %xmm1
	vmovupd	%xmm1, (%rdx)
	addq	$16, %rsi
	addq	$16, %rdx

.Ltail1:
	testl	$1, %r8d
	jz	.Ldone

	/* 1 double: scalar */
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm1
	vaddsd	(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	/* addq $8,%rsi / addq $8,%rdx would be the final "end pointer" values
	   but they are never used again */

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
