/* scal(n, a, x): x[i] *= a for i = 0 .. n-1  (x updated in place)
 *
 * System V AMD64: rdi = n, xmm0 = a, rsi = x
 * AVX/AVX2 only (no AVX-512).  Unaligned accesses, up to 8-byte alignment of x.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	/* Guard against non-positive n (contract says n >= 1). */
	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd	%xmm0, %ymm0		/* ymm0 = [a, a, a, a] (xmm0 low lane = a) */

	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n & ~3 : end of vector part */
	xorl	%ecx, %ecx			/* i = 0 */

	testq	%rax, %rax
	je	.Lscalar			/* n < 4: only scalar part */

	.p2align 4
.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector

.Lscalar:					/* remaining i .. n-1 */
	cmpq	%rdi, %rcx
	jae	.Ldone

	.p2align 4
.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1		/* uses low lane of xmm0 = a */
	vmovsd	%xmm1, (%rsi,%rcx,8)
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret			/* rax/rcx are caller-saved; nothing to restore */

	.size	scal, .-scal

	.section .note.GNU-stack,"",@progbits
