	.text
	.globl scal
	.type scal, @function

/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *   n  : %rdi
 *   a  : %xmm0
 *   x  : %rsi
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 */
scal:
	testq	%rdi, %rdi
	jle	.Lret				# nothing to do for n <= 0

	movq	%rdi, %rcx			# rcx = element counter
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = [a a a a]

	/*
	 * Scalar prologue: move rsi up to a 32-byte boundary so the
	 * vector loop can use aligned stores (still unaligned-safe code).
	 * At most 3 iterations of this loop are executed.
	 */
.Lalign:
	testq	$31, %rsi
	jz	.Laligned
	vmulsd	(%rsi), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lalign
	jmp	.Lret

.Laligned:
	/* rdx = number of 4-double (ymm) chunks available */
	movq	%rcx, %rdx
	shrq	$2, %rdx

	/* Process 16 doubles (4 ymm registers) per iteration when possible */
	movq	%rdx, %r8
	shrq	$2, %r8				# r8 = big-iteration count
	testq	%r8, %r8
	jz	.Lchunk_prep

.Lbig:
	vmovupd	(%rsi), %ymm1
	vmovupd	32(%rsi), %ymm2
	vmovupd	64(%rsi), %ymm3
	vmovupd	96(%rsi), %ymm4
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm1, (%rsi)
	vmovupd	%ymm2, 32(%rsi)
	vmovupd	%ymm3, 64(%rsi)
	vmovupd	%ymm4, 96(%rsi)
	addq	$128, %rsi
	subq	$16, %rcx
	decq	%r8
	jnz	.Lbig

.Lchunk_prep:
	andq	$3, %rdx			# remaining 4-double chunks
	jz	.Ltail

.Lchunk:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi
	subq	$4, %rcx
	decq	%rdx
	jnz	.Lchunk

.Ltail:
	/* rcx now holds the remaining 0..3 elements */
	testq	%rcx, %rcx
	jz	.Lret

.Ltail_loop:
	vmulsd	(%rsi), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jnz	.Ltail_loop

.Lret:
	vzeroupper
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
