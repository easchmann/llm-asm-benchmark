	.file	"scal.S"
	.text
	.globl	scal
	.type	scal, @function

/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64: n in rdi, a in xmm0, x in rsi.
 * Computes x[i] = a * x[i] for i = 0 .. n-1 (in place).
 */

scal:
	/* ymm0 = [a, a, a, a]; its low 64 bits stay equal to a for the tail. */
	vbroadcastsd	%xmm0, %ymm0

	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & ~3 : end of the vector part */
	xorl	%ecx, %ecx		/* i = 0 */

	.p2align 4
.Lvec:
	cmpq	%rax, %rcx
	jge	.Ltail			/* fewer than 4 elements left */
	vmovupd	(%rsi,%rcx,8), %ymm1	/* x[i..i+3], unaligned */
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec

	.p2align 4
.Ltail:
	cmpq	%rdi, %rcx
	jge	.Ldone			/* scalars exhausted */
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1	/* a * x[i] */
	vmovsd	%xmm1, (%rsi,%rcx,8)
	addq	$1, %rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
