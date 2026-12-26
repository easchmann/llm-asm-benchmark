/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *   y[i] += a * x[i],   i = 0 .. n-1     (x, y have n doubles, do not overlap)
 *
 * System V AMD64 ABI:
 *   %rdi = n (long), %xmm0 = a (double), %rsi = x, %rdx = y
 *
 * Implementation:
 *   - broadcast 'a' into a 256-bit register (AVX)
 *   - main loop: 8 elements/iteration (2 wide ymm ops, unrolled for
 *     throughput), disjoint unaligned loads/stores
 *   - tail: 4 elements (1 ymm op), then scalar SSE-lite (VEX scalar
 *     doubles) for the last 0..3 elements
 *   - only caller-saved registers used (%rcx, %r8, %r9, %xmm/ymm);
 *     no callee-saved registers modified, no calls made
 *   - vzeroupper before returning keeps the caller's legacy-SSE paths happy
 *
 * Requires AVX (256-bit packed doubles).  No AVX-512 is used.
 */

	.text
	.arch	avx				/* gate: we need AVX encoding */
	.p2align 4
	.globl	axpy
	.type	axpy, @function

axpy:
	/* where the doubles are (no alignment assumption anywhere) */
	subq	$8, %rsp
	vmovsd	%xmm0, (%rsp)			/* spill 'a' (red zone not needed) */
	vbroadcastsd	(%rsp), %ymm1		/* ymm1 = [a a a a] */

	movq	%rdi, %rcx			/* rcx = remaining count   */
	movq	%rsi, %r8			/* r8  = x pointer         */
	movq	%rdx, %r9			/* r9  = y pointer (in/out) */

	/* ---- main loop: 8 doubles / iteration ---- */
	cmpq	$8, %rcx
	jl	.Ltail

	.p2align 4
.Lb8:
	vmovupd	0(%r8),  %ymm2
	vmovupd	0(%r9),  %ymm3
	vmovupd	32(%r8), %ymm4
	vmovupd	32(%r9), %ymm5

	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm4, %ymm4

	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4

	vmovupd	%ymm2, 0(%r9)
	vmovupd	%ymm4, 32(%r9)

	addq	$64, %r8
	addq	$64, %r9
	subq	$8, %rcx
	cmpq	$8, %rcx
	jge	.Lb8

	/* ---- tail: 4 doubles / iteration ---- */
.Ltail:
	cmpq	$4, %rcx
	jl	.Lscalar

	.p2align 4
.Lb4:
	vmovupd	0(%r8), %ymm2
	vmovupd	0(%r9), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, 0(%r9)

	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %rcx
	cmpq	$4, %rcx
	jge	.Lb4

	/* ---- scalar tail: whatever is left ---- */
.Lscalar:
	testq	%rcx, %rcx
	jle	.Ldone

	.p2align 4
.Ls1:
	vmovsd	0(%r8), %xmm2
	vmovsd	0(%r9), %xmm3
	vmulsd	%xmm0, %xmm2, %xmm2		/* xmm0 still holds a */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, 0(%r9)

	addq	$8, %r8
	addq	$8, %r9
	subq	$1, %rcx
	jne	.Ls1

.Ldone:
	vzeroupper
	addq	$8, %rsp
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
