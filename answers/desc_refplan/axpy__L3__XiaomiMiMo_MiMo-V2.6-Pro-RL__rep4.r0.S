/*
 * axpy(long n, double a, const double *x, double *y)
 *   y[i] += a * x[i],   i = 0 .. n-1     (AVX/AVX2, System V AMD64 ABI)
 *
 * Registers:
 *   rdi = n, rsi = x, rdx = y, xmm0 = a  (System V argument registers)
 *   rcx = i (element index), rax = n & ~3 (end of the vector part)
 *   ymm0 = a broadcast to 4 lanes (its low lane is still a), ymm1 = temp
 * All used registers are caller-saved; the stack is not touched.
 */

	.file	"axpy.S"
	.text
	.globl	axpy
	.p2align	4
	.type	axpy, @function
axpy:
	/* ymm0 = (a, a, a, a); xmm0 low lane remains a for the scalar tail. */
	vbroadcastsd	%xmm0, %ymm0

	xorl	%ecx, %ecx			/* i = 0 */
	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n & ~3 */

	/* --- vector part: 4 doubles per iteration ------------------- */
	cmpq	%rax, %rcx
	jae	.Lscalar			/* n < 4 -> skip vector loop */
	.p2align	4
.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3] (unaligned) */
	vmulpd	%ymm0, %ymm1, %ymm1		/* ymm1 = x * a */
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	/* ymm1 = a*x + y */
	vmovupd	%ymm1, (%rdx,%rcx,8)		/* y[i..i+3] = ... */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector

	/* --- scalar tail: the remaining n % 4 elements -------------- */
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	.p2align	4
.Ltail:
	vmovsd	(%rsi,%rcx,8), %xmm1		/* xmm1 = x[i] */
	vmulsd	%xmm0, %xmm1, %xmm1		/* xmm1 = x[i] * a */
	vaddsd	(%rdx,%rcx,8), %xmm1,	%xmm1	/* xmm1 = a*x[i] + y[i] */
	vmovsd	%xmm1, (%rdx,%rcx,8)		/* y[i] = ... */
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
