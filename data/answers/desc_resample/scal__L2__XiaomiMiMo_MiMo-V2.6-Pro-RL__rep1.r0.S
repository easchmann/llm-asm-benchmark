	.file	"scal.S"

/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n  -> %rdi (long)
 *                      a  -> %xmm0 (double)
 *                      x  -> %rsi (double *)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 *
 * Strategy:
 *   - broadcast a to all four lanes of a ymm register
 *   - a short scalar prologue so that x becomes 32-byte aligned
 *   - a vector kernel (4 doubles per step, AVX, aligned moves)
 *   - a tail: 2 doubles (SSE width) and/or 1 double (scalar)
 */

	.text
	.p2align	4
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi		/* if (n <= 0) nothing to do */
	jle	.Ldone

	/* ymm1 = [a a a a]; memory form of vbroadcastsd (AVX1-safe) */
	subq	$8, %rsp
	vmovsd	%xmm0, (%rsp)
	vbroadcastsd	(%rsp), %ymm1
	addq	$8, %rsp

	/* k = #elements to touch before x is 32-byte aligned, 0 .. 3 */
	movq	%rsi, %rax
	negq	%rax
	andq	$31, %rax
	shrq	$3, %rax
	jz	.Lvec			/* x already 32-byte aligned */
	cmpq	%rax, %rdi
	jbe	.Ltail			/* 1 <= n <= k <= 3: tail handles all */

	/* scalar prologue: k (1..3) elements, makes x 32-byte aligned */
	.p2align	4
.Lprefix:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	subq	$1, %rdi
	subq	$1, %rax
	jnz	.Lprefix

	/* vector kernel: 4 doubles per iteration, aligned accesses */
.Lvec:
	cmpq	$4, %rdi
	jb	.Ltail
	.p2align	4
.Lloop:
	vmovapd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovapd	%ymm2, (%rsi)
	addq	$32, %rsi
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lloop

	/* tail: 0 .. 3 doubles left */
.Ltail:
	cmpq	$2, %rdi
	jb	.Lone
	vmovupd	(%rsi), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm2
	vmovupd	%xmm2, (%rsi)
	addq	$16, %rsi
	subq	$2, %rdi
.Lone:
	testq	%rdi, %rdi
	jz	.Ldone
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
