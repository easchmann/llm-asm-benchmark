/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64:  n  -> rdi
 *                  a  -> xmm0
 *                  x  -> rsi
 *
 * In-place scaling: x[i] = a * x[i] for i = 0 .. n-1
 * Vector part processes 4 doubles at a time with AVX,
 * scalar tail (0..3 elements) with VEX-encoded SSE2 scalar ops.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	vbroadcastsd	%xmm0, %ymm0		/* ymm0 = a,a,a,a (xmm0 keeps a) */

	test	%rdi, %rdi			/* n <= 0: nothing to do (n >= 1 normally) */
	jle	.Ldone

	mov	%rdi, %rax
	and	$-4, %rax			/* rax = (n / 4) * 4, end of vector part */
	xor	%ecx, %ecx			/* rcx = i = 0 */

	cmp	%rax, %rcx
	jae	.Lscalar			/* fewer than 4 elements */

	.p2align 4,,15
.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3] (unaligned) */
	vmulpd	%ymm0, %ymm1, %ymm1		/* ymm1 = a * ymm1          */
	vmovupd	%ymm1, (%rsi,%rcx,8)		/* x[i..i+3] = ymm1          */
	add	$4, %rcx
	cmp	%rax, %rcx
	jb	.Lvector

.Lscalar:
	cmp	%rdi, %rcx
	jae	.Ldone

	.p2align 4,,15
.Ltail:
	vmovsd	(%rsi,%rcx,8), %xmm1		/* xmm1 = x[i]   */
	vmulsd	%xmm0, %xmm1, %xmm1		/* xmm1 = a * x[i] */
	vmovsd	%xmm1, (%rsi,%rcx,8)		/* x[i] = xmm1   */
	inc	%rcx
	cmp	%rdi, %rcx
	jb	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
