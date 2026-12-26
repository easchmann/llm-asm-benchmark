/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * Computes  y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 *
 * System V AMD64 ABI:  rdi = n, xmm0 = a, rsi = x, rdx = y
 * x and y never overlap, n >= 1.
 *
 * Uses AVX/AVX2 256-bit vectors for the bulk and SSE2 for the tail.
 */

	.text
	.globl	axpy
	.type	axpy, @function
	.p2align 4
axpy:
	# Broadcast the scalar a into all four lanes of ymm0.
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = [ a, a, a, a ]

	# ------------------------------------------------------------------
	# Main loop: process 4 doubles (32 bytes) per iteration.
	# ------------------------------------------------------------------
	movq	%rdi, %rcx
	shrq	$2, %rcx			# rcx = n / 4  (full blocks)
	jz	.Lremainder			# n < 4 -> only the tail

	.p2align 4
.Lloop4:
	vmovupd	(%rsi), %ymm1			# ymm1 = x[i .. i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# ymm1 = a * x[i .. i+3]
	vaddpd	(%rdx), %ymm1, %ymm1		# ymm1 += y[i .. i+3]
	vmovupd	%ymm1, (%rdx)			# y[i .. i+3] = result

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lloop4

	# ------------------------------------------------------------------
	# Tail: n % 4 elements, 0 .. 3.  Handled with 2-wide then 1-wide.
	# ------------------------------------------------------------------
.Lremainder:
	andq	$3, %rdi			# rdi = n % 4
	je	.Ldone

	cmpq	$2, %rdi
	jb	.Ltail1

.Ltail2:					# two elements, SSE2 (128-bit)
	movupd	(%rsi), %xmm1			# xmm1 = [ x0, x1 ]
	mulpd	%xmm0, %xmm1			# xmm0 low 128 bits are [ a, a ]
	addpd	(%rdx), %xmm1
	movupd	%xmm1, (%rdx)

	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2, %rdi
	je	.Ldone				# was exactly 2 -> finished

.Ltail1:					# single element, SSE2 scalar
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%rdx), %xmm1
	movsd	%xmm1, (%rdx)

.Ldone:
	# Clean up the upper 128 bits of the YMM registers to avoid
	# AVX<->SSE transition penalties in the caller.
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
