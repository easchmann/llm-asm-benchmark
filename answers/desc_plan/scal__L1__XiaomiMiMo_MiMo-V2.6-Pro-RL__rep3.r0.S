/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:   n -> %rdi,  a -> %xmm0,  x -> %rsi
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 *
 * Strategy:
 *   n4 = n & ~3   elements handled 4 at a time with 256-bit AVX packed doubles
 *   if (n & 2)    one 16-byte (2 doubles) operation
 *   if (n & 1)    one 8-byte  (1 double)  operation
 * The three stages tile x[0..n-1] exactly: no access ever goes out of bounds,
 * so no full-vector load + masked store trick is used.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	/* n in %rdi, a in %xmm0, x in %rsi */
	testq	%rdi, %rdi			/* nothing to do if n <= 0 */
	jle	.Ldone

	/* broadcast the scalar a */
	vbroadcastsd	%xmm0, %ymm1		/* ymm1 = (a,a,a,a) */
	vunpcklpd	%xmm0, %xmm0, %xmm2	/* xmm2 = (a,a)      */

	/* split n into a multiple of 4 and the 0..3 leftover elements */
	movq	%rdi, %rdx
	andq	$-4, %rdx			/* rdx = n & ~3  (vector count) */
	movl	%edi, %r9d
	andl	$3, %r9d			/* r9  = n & 3   (tail selector) */

	movq	%rsi, %rax			/* running pointer p = x + 8*i */

	/* ---- main AVX loop: 4 doubles per iteration ---- */
	testq	%rdx, %rdx
	je	.Ltail
	.p2align 4,,15
.Lvloop:
	vmovupd	(%rax), %ymm3			/* unaligned 32-byte load  */
	vmulpd	%ymm1, %ymm3, %ymm3		/* * (a,a,a,a)             */
	vmovupd	%ymm3, (%rax)			/* store back, in place    */
	addq	$32, %rax			/* advance over 4 doubles  */
	subq	$4, %rdx
	jne	.Lvloop

.Ltail:
	/* ---- 2-element (16-byte) tail ---- */
	testb	$2, %r9b
	je	.Ltail1
	vmovupd	(%rax), %xmm3
	vmulpd	%xmm2, %xmm3, %xmm3
	vmovupd	%xmm3, (%rax)
	addq	$16, %rax

.Ltail1:
	/* ---- 1-element (8-byte) tail ---- */
	testb	$1, %r9b
	je	.Lend
	vmovsd	(%rax), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%rax)

.Lend:
	vzeroupper				/* avoid AVX->SSE transition penalty */
.Ldone:
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
