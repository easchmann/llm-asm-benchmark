/*
 * scal — x = a * x  (BLAS dscal)
 *
 * System V AMD64 ABI:
 *   %rdi   = n   (long)
 *   %xmm0  = a   (double)
 *   %rsi   = x   (double *)
 *
 * The array is updated in place.  SSE2 / AVX2 only, no external calls.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	/* n <= 0: nothing to do */
	testq	%rdi, %rdi
	jle	.Lret

	/* broadcast scalar a across all four lanes of ymm1 */
	vbroadcastsd	%xmm0, %ymm1

	/* main loop: 4 doubles (32 bytes) per iteration, unaligned ok */
.Lvec:
	cmpq	$4, %rdi
	jl	.Ltail
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)
	addq	$32, %rsi
	subq	$4, %rdi
	jmp	.Lvec

	/* remaining 0..3 elements, one double at a time */
.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone
.Lscalar:
	vmulsd	(%rsi), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jnz	.Lscalar

.Ldone:
	/* clean AVX/SSE transition state */
	vzeroupper
.Lret:
	ret

	.size	scal, .-scal

	.section .note.GNU-stack,"",@progbits
