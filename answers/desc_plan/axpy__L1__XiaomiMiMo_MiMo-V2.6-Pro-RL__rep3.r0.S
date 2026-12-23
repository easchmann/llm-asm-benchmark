	.file	"axpy.S"

/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 ABI arguments:
 *   rdi = n          long
 *   xmm0 = a         double
 *   rsi  = x         const double *
 *   rdx  = y         double *  (in/out)
 *
 * Computes y[i] = a * x[i] + y[i] for i = 0 .. n-1, with separate mul and add
 * roundings (no FMA, so results are bit-identical to the C reference).
 *
 * Leaf function: no stack usage, no callee-saved registers touched.
 */

	.text
	.globl	axpy
	.p2align 4,,15
	.type	axpy, @function
axpy:
	/* Broadcast a into all four 64-bit lanes of ymm1. xmm0 is preserved. */
	vbroadcastsd	%xmm0, %ymm1

	/* Split n: rcx = q = n >> 2 (full 4-double vector blocks),
	 *          r8  = r = n &  3 (leftover elements, 0..3).
	 * All accesses stay inside the arrays: the vector loop touches
	 * indices 0 .. 4q-1, the scalar tail 4q .. n-1. */
	movq	%rdi, %rcx
	shrq	$2, %rcx
	movq	%rdi, %r8
	andq	$3, %r8

	/* Vector kernel: 4 packed doubles (32 bytes) per iteration. */
	testq	%rcx, %rcx
	je	.Ltail

	.p2align 4
.Lvloop:
	vmovupd	(%rsi), %ymm2		/* ymm2 = x[i..i+3]          */
	vmulpd	%ymm1, %ymm2, %ymm2	/* ymm2 = a * x[i..i+3]      */
	vmovupd	(%rdx), %ymm3		/* ymm3 = y[i..i+3]          */
	vaddpd	%ymm3, %ymm2, %ymm2	/* ymm2 = a*x[i..i+3] + y[…] */
	vmovupd	%ymm2, (%rdx)		/* y[i..i+3] = ymm2          */
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$1, %rcx
	jne	.Lvloop

	/* Scalar tail: 0..3 leftover elements, exactly 8-byte accesses. */
.Ltail:
	testq	%r8, %r8
	je	.Ldone

	.p2align 4
.Lsloop:
	vmovsd	(%rsi), %xmm2		/* xmm2 = x[i]          */
	vmulsd	%xmm0, %xmm2, %xmm2	/* xmm2 = a * x[i]      */
	vmovsd	(%rdx), %xmm3		/* xmm3 = y[i]          */
	vaddsd	%xmm3, %xmm2, %xmm2	/* xmm2 = a*x[i] + y[i] */
	vmovsd	%xmm2, (%rdx)		/* y[i] = xmm2          */
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %r8
	jne	.Lsloop

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
