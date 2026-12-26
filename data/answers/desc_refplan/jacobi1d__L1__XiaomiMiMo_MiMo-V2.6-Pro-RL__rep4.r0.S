/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Implementation uses "half-steps": each half step computes
 *     dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i = 1 .. n-2
 * reading src and writing dst, then the two pointers are swapped.
 * The first half step reads A and writes B, the second reads B and
 * writes A, and so on.  There are 2 * tsteps half steps, so at the
 * end the pointers are back to A and B (their state is irrelevant
 * on return, but it keeps the loop trivial).
 *
 * Only elements 1 .. n-2 are ever written, so the boundary values in
 * both arrays stay untouched.  The interior is split into a vector
 * part covering i = 1 .. ((n-2) & -4) and a scalar part for whatever
 * is left, so no lane ever reads past index n-1.
 */

	.section	.rodata
	.align	32
.LC0:
	.double	3.0, 3.0, 3.0, 3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.p2align	4
jacobi1d:
	testq	%rdi, %rdi			/* no work if tsteps <= 0 */
	jle	.Lno_work

	leaq	(%rdi,%rdi), %rdi		/* rdi = 2 * tsteps half steps */

	leaq	-2(%rsi), %r8			/* n - 2 */
	andq	$-4, %r8			/* (n-2) rounded down to mult. of 4 */
	incq	%r8				/* end (exclusive) of vector part */
	leaq	-1(%rsi), %r9			/* end (exclusive) of interior */

	vmovupd	.LC0(%rip), %ymm2		/* 3.0 in all four lanes */

	.p2align	4
.Lhalf_step:
	movq	$1, %rax			/* i = 1 */

	/* ---- vector part: 4 new values per iteration ---------------- */
	.p2align	4
.Lvec:
	cmpq	%r8, %rax
	jae	.Lscal
	vmovupd	-8(%rdx,%rax,8), %ymm0		/* src[i-1 .. i+2] */
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0	/* + src[i   .. i+3] */
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0	/* + src[i+1 .. i+4] */
	vdivpd	%ymm2, %ymm0, %ymm0		/* / 3.0 */
	vmovupd	%ymm0, (%rcx,%rax,8)		/* dst[i .. i+3] */
	addq	$4, %rax
	jmp	.Lvec

	/* ---- scalar tail for the remaining interior elements -------- */
	.p2align	4
.Lscal:
	cmpq	%r9, %rax
	jae	.Lswap
	vmovsd	-8(%rdx,%rax,8), %xmm0		/* src[i-1] */
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0	/* + src[i]   */
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0	/* + src[i+1] */
	vdivsd	%xmm2, %xmm0, %xmm0		/* / 3.0  (xmm2[0] = 3.0) */
	vmovsd	%xmm0, (%rcx,%rax,8)		/* dst[i] */
	incq	%rax
	jmp	.Lscal

	/* ---- exchange src and dst, next half step ------------------- */
.Lswap:
	movq	%rdx, %r10
	movq	%rcx, %rdx
	movq	%r10, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	vzeroupper
	ret

.Lno_work:
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
