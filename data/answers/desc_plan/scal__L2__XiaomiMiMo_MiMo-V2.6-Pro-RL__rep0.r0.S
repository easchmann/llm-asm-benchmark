/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  rdi = n, xmm0 = a, rsi = x  (x updated in place).
 * AVX/AVX2 only, no AVX-512, no calls, no stack, no callee-saved registers.
 *
 * Strategy:  floor(n/4) AVX2 iterations of 4 doubles, one 128-bit pass for
 * 2 remaining elements, one scalar pass for 1 remaining element.
 * All memory accesses use unaligned VEX-encoded forms and only touch
 * bytes inside [x, x + 8*n); no over-read, no masking needed.
 */

	.text
	.globl scal
	.type scal, @function
scal:
	/* ymm1 = [a,a,a,a]; its low 128 bits (xmm1) = [a,a] for the 2-wide tail */
	vbroadcastsd	%xmm0, %ymm1

	.p2align 5
.Lloop4:
	cmpq	$4, %rdi
	jb	.Ltail2

	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%rsi)

	addq	$32, %rsi
	subq	$4, %rdi
	jmp	.Lloop4

.Ltail2:
	cmpq	$2, %rdi
	jb	.Ltail1

	vmovupd	(%rsi), %xmm3
	vmulpd	%xmm1, %xmm3, %xmm3
	vmovupd	%xmm3, (%rsi)

	addq	$16, %rsi
	subq	$2, %rdi

.Ltail1:
	cmpq	$1, %rdi
	jb	.Ldone

	vmovsd	(%rsi), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%rsi)

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
