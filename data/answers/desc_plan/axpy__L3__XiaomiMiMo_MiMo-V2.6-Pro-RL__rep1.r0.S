/* axpy(long n, double a, const double *x, double *y)
 *
 * Compute y[i] = a * x[i] + y[i] for i = 0 .. n-1, in place on y.
 *
 * System V AMD64:  n -> %rdi,  a -> %xmm0,  x -> %rsi,  y -> %rdx
 *
 * Strategy: broadcast `a` into all four 64-bit lanes of %ymm0 (its low 128
 * bits then hold two copies of `a`, and lane 0 holds the scalar `a`), process
 * 4 doubles per iteration with AVX, then handle the (n & 3) leftovers with one
 * 2-wide AVX block and at most one scalar operation.  All loads/stores use
 * unaligned forms so no alignment of x or y is assumed.  Multiply and add are
 * kept as separate operations (no FMA) to match the rounding of the C code.
 * No callee-saved registers are used and no stack frame is created.
 */

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	/* a in every 64-bit lane of %ymm0 (%xmm0 lane0 = a still). */
	vbroadcastsd	%xmm0, %ymm0

	/* q = n >> 2 vector blocks, r = n & 3 tail elements. */
	movq	%rdi, %r8
	shrq	$2, %r8
	movq	%rdi, %r9
	andq	$3, %r9

	testq	%r8, %r8
	jz	.Ltail

	/* Main loop: 4 doubles per iteration, 32 bytes of stride. */
	.p2align 4
.Lvec:
	vmovupd	(%rsi), %ymm1		/* x block */
	vmovupd	(%rdx), %ymm2		/* y block */
	vmulpd	%ymm1, %ymm0, %ymm1	/* a * x */
	vaddpd	%ymm2, %ymm1, %ymm1	/* y + a*x */
	vmovupd	%ymm1, (%rdx)		/* store back to y */
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%r8
	jnz	.Lvec

.Ltail:
	/* At most one 2-wide block, only if r >= 2. */
	cmpq	$2, %r9
	jb	.Lscalar_check

	vmovupd	(%rsi), %xmm1
	vmovupd	(%rdx), %xmm2
	vmulpd	%xmm0, %xmm1, %xmm1
	vaddpd	%xmm2, %xmm1, %xmm1
	vmovupd	%xmm1, (%rdx)
	addq	$16, %rsi
	addq	$16, %rdx

.Lscalar_check:
	/* One scalar element, only if r is odd (r == 1 or 3). */
	testq	$1, %r9
	jz	.Ldone

	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
