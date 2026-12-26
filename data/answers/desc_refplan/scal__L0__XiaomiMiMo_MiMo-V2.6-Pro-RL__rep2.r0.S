/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64: n in rdi, a in xmm0, x in rsi.
 * Computes x[i] = a * x[i] for i = 0 .. n-1 (in place, n >= 1).
 */

	.text
	.globl scal
	.type scal, @function
scal:
	vbroadcastsd %xmm0, %ymm0	/* ymm0 = {a,a,a,a}; xmm0 low lane stays a */

	xorl	%ecx, %ecx		/* i = 0 */
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & ~3 : end of vector part */
	testq	%rax, %rax
	jz	.Ltail			/* n < 4: skip the vector loop */

	.p2align 4
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1	/* unaligned: only 8-byte alignment */
	vmulpd	%ymm0, %ymm1, %ymm1	/* a * x[i..i+3] */
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec			/* rcx, rax >= 0: unsigned compare ok */

.Ltail:
	.p2align 4
.Ltail_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1	/* xmm1 = a * x[i] */
	vmovsd	%xmm1, (%rsi,%rcx,8)
	addq	$1, %rcx
	jmp	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
