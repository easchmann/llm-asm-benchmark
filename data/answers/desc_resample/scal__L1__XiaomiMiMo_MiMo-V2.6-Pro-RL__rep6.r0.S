/*
 *  void scal(long n, double a, double *x);
 *
 *  System V AMD64 ABI:
 *      n   -> %rdi
 *      a   -> %xmm0
 *      x   -> %rsi
 *
 *  Computes x[i] = a * x[i] for i = 0 .. n-1 (in place).
 *
 *  Implementation: AVX2 vector path (4 doubles per ymm, unrolled x2 => 8 per
 *  iteration), a 4-wide remainder block, and an SSE2 scalar tail.
 *  Unaligned accesses use movupd, so x needs no particular alignment.
 */

	.file	"scal.S"
	.text
	.globl	scal
	.type	scal, @function
	.p2align 4
scal:
	/* broadcast a to all four lanes of ymm3: [a a a a] */
	vbroadcastsd	%xmm0, %ymm3

	/* ---- vector blocks of 8 doubles (64 bytes) ---- */
	movq	%rdi, %rcx
	shrq	$3, %rcx		/* rcx = n / 8 */
	je	.Lleft4

	.p2align 4
.Lloop8:
	vmovupd	0(%rsi), %ymm1
	vmovupd	32(%rsi), %ymm2
	vmulpd	%ymm3, %ymm1, %ymm1
	vmulpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm1, 0(%rsi)
	vmovupd	%ymm2, 32(%rsi)
	addq	$64, %rsi
	decq	%rcx
	jnz	.Lloop8

	/* ---- optional vector block of 4 doubles (32 bytes) ---- */
.Lleft4:
	testq	$4, %rdi		/* n & 4 ? */
	je	.Lscalar

	vmovupd	0(%rsi), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, 0(%rsi)
	addq	$32, %rsi

	/* ---- scalar tail: n & 3 elements ---- */
.Lscalar:
	movq	%rdi, %rcx
	andq	$3, %rcx		/* rcx = n & 3 */
	jz	.Ldone

	.p2align 4
.Lloop1:
	vmovsd	0(%rsi), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, 0(%rsi)
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lloop1

.Ldone:
	/* clean upper ymm state to avoid AVX/SSE transition penalties
	 * in the caller */
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
