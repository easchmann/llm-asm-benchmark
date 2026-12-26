	.text
	.globl	scal
	.type	scal, @function
scal:
	/* System V: rdi = n, xmm0 = a, rsi = x */
	vzeroupper

	vmovddup	xmm0, xmm0		/* broadcast a to xmm0 lanes */
	vinsertf128	$1, xmm0, %ymm0, %ymm0	/* a in all four ymm lanes
						   (low lane = a for scalar part) */

	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & -4 (vector end index) */
	xorl	%ecx, %ecx		/* i = 0 */

	/* ---- vector part: 4 doubles at a time ---- */
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lscalar
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec

	/* ---- scalar tail: remaining 0-3 elements ---- */
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNUstack,"",@progbits
