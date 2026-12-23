/* void scal(long n, double a, double *x)
 *
 * Computes x = a * x in place for a vector x of n doubles.
 *
 * System V AMD64 ABI argument locations:
 *   rdi = n        (n >= 1)
 *   xmm0 = a       (scalar in low 64 bits)
 *   rsi = x        (base pointer of the double array)
 *
 * Strategy:
 *   - Broadcast a into all four lanes of ymm0 (AVX2).
 *   - Vector loop: process floor(n/4) blocks of 4 doubles with
 *     unaligned 256-bit vmovupd/vmulpd/vmovupd (index used with scale 8,
 *     stride 32 bytes per iteration).
 *   - Scalar tail: process the remaining n & 3 doubles (0..3 of them)
 *     with SSE2 movsd/mulsd, reusing the still-intact low lane of xmm0.
 *     The tail starts exactly where the vector loop left off, so no
 *     element is ever multiplied twice (important for an in-place op).
 *   - vzeroupper before ret since YMM state was dirtied.
 *
 * Only caller-saved registers are used (rax, rcx, rdx, rsi, rdi,
 * xmm0, xmm1, ymm0, ymm1); no stack frame, no calls.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a, a, a, a}
	movq	%rdi, %rcx
	shrq	$2, %rcx			# rcx = n >> 2 (4-wide trip count)
	movq	%rdi, %rdx
	andq	$3, %rdx			# rdx = n & 3 (tail count, 0..3)
	xorl	%eax, %eax			# rax = element index i = 0

	testq	%rcx, %rcx
	je	.Ltail				# n < 4: skip the vector loop

.Lvec4:
	vmovupd	(%rsi,%rax,8), %ymm1		# load x[i..i+3] (unaligned safe)
	vmulpd	%ymm0, %ymm1, %ymm1		# x[i..i+3] * a (4 lanes at once)
	vmovupd	%ymm1, (%rsi,%rax,8)		# store back in place
	addq	$4, %rax			# advance by 4 elements (32 bytes)
	subq	$1, %rcx
	jne	.Lvec4

.Ltail:
	testq	%rdx, %rdx
	je	.Ldone				# n multiple of 4: nothing left

.Lscalar:
	movsd	(%rsi,%rax,8), %xmm1		# load x[i]
	mulsd	%xmm0, %xmm1			# x[i] * a (low lane of xmm0 intact)
	movsd	%xmm1, (%rsi,%rax,8)		# store back in place
	addq	$1, %rax			# advance by 1 element (8 bytes)
	subq	$1, %rdx
	jne	.Lscalar

.Ldone:
	vzeroupper				# avoid AVX-SSE transition penalty
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
