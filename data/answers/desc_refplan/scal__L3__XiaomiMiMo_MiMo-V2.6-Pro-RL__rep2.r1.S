	.text
	.globl	scal
	.type	scal, @function
scal:
	/* System V ABI: rdi = n, xmm0 = a, rsi = x  (n >= 1) */

	/* Broadcast a into all four 64-bit lanes of ymm0.
	   Low lane of xmm0 stays equal to a for the scalar tail. */
	vmovddup	%xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & -4 (vector end index) */
	xorl	%ecx, %ecx		/* i = 0 */

	/* ---- vector part: 4 doubles per iteration ---- */
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lscalar
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec

	/* ---- scalar tail: remaining 0-3 elements (none goes past n) ---- */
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
