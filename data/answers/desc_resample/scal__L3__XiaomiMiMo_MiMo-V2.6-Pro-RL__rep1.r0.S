/* scal(long n, double a, double *x)
 *
 * System V AMD64 ABI:
 *   rdi   = n   (long)
 *   xmm0  = a   (double)
 *   rdx   = x   (double *)
 *
 * Multiplies every element of x by a, in place.
 */

	.text
	.globl	scal
	.type	scal, @function
	.p2align 4
scal:
	/* Broadcast 'a' into ymm8 (4-wide) and keep the scalar in xmm9. */
	vbroadcastsd	%xmm0, %ymm8
	vmovapd		%xmm0, %xmm9

	movq	%rdi, %rcx
	shrq	$3, %rcx		/* rcx = n / 8 : number of 8-element blocks */

	movq	%rdi, %r8
	shrq	$2, %r8
	andq	$1, %r8			/* one extra 4-element block if bit 2 of n set */

	andq	$3, %rdi		/* rdi = n & 3 : tail count (0..3) */

	testq	%rcx, %rcx
	je	.Lblock4_test

	.p2align 4
.Lloop8:
	vmovupd	(%rdx), %ymm0
	vmovupd	32(%rdx), %ymm1
	vmulpd	%ymm8, %ymm0, %ymm0
	vmulpd	%ymm8, %ymm1, %ymm1
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm1, 32(%rdx)
	addq	$64, %rdx
	decq	%rcx
	jnz	.Lloop8

.Lblock4_test:
	testq	%r8, %r8
	je	.Ltail

	vmovupd	(%rdx), %ymm0
	vmulpd	%ymm8, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx

	.p2align 4
.Ltail:
	cmpq	$2, %rdi
	jl	.Ltail1

	vmovupd	(%rdx), %xmm0
	vmulpd	%xmm9, %xmm0, %xmm0	/* xmm9 = [a, a] in the low 128 bits */
	vmovupd	%xmm0, (%rdx)
	addq	$16, %rdx
	subq	$2, %rdi

	.p2align 4
.Ltail1:
	testq	%rdi, %rdi
	je	.Ldone

	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
