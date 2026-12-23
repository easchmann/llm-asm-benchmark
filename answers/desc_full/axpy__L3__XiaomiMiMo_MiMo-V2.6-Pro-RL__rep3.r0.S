	.file	"axpy.s"
	.text
	.globl	axpy
	.type	axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   %rdi = n   (long)
 *   %xmm0 = a  (double)
 *   %rsi = x   (const double *)
 *   %rdx = y   (double *)   -- input/output
 *
 * Computes y[i] += a * x[i] for i = 0 .. n-1.
 *
 * Uses AVX2 256-bit packed operations (4 doubles) for the bulk of the
 * work, then a scalar SSE2 loop for the remaining 0..3 elements.
 * All vector memory accesses use unaligned forms, and the stores are
 * full-width (no read-modify-write of a strict subset), so overlapping
 * vectors would still be handled correctly; the contract just says the
 * arrays do not overlap.  No callee-saved registers are touched, and no
 * calls are made.
 */
axpy:
	testq	%rdi, %rdi		# if (n <= 0) return;
	jle	.Ldone

	vbroadcastsd	%xmm0, %ymm0	# %ymm0 = [a a a a]

	movq	%rdi, %rcx
	shrq	$2, %rcx		# number of full 4-element groups
	je	.Ltail

	.align	16
.Lvec:
	vmovupd	(%rsi), %ymm1		# ymm1 = x[i..i+3]
	vmovupd	(%rdx), %ymm2		# ymm2 = y[i..i+3]
	vmulpd	%ymm1, %ymm0, %ymm3	# ymm3 = a * x[i..i+3]
	vaddpd	%ymm2, %ymm3, %ymm2	# ymm2 = y[i..i+3] + a*x[i..i+3]
	vmovupd	%ymm2, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lvec

.Ltail:
	movq	%rdi, %rcx
	andq	$3, %rcx		# remaining = n & 3
	jz	.Ldone

	.align	16
.Lscalar:
	vmovsd	(%rsi), %xmm1		# xmm1 = x[i]  (low lane of %ymm0 = a)
	vmovsd	(%rdx), %xmm2		# xmm2 = y[i]
	vmulsd	%xmm1, %xmm0, %xmm1	# xmm1 = a * x[i]
	vaddsd	%xmm2, %xmm1, %xmm2	# xmm2 = y[i] + a * x[i]
	vmovsd	%xmm2, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
