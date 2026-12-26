/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64: n -> rdi, a -> xmm0, x -> rsi, y -> rdx
 *
 * Computes y[i] += a * x[i] for i = 0 .. n-1.
 * x and y are 8-byte aligned but not necessarily 32-byte aligned,
 * so all vector accesses use unaligned forms.
 */

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	/* ymm0 = (a, a, a, a).  The low lane keeps the value of a,
	   so xmm0 still holds a for the scalar tail. */
	vbroadcastsd	%xmm0, %ymm0

	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & ~3 : end of the 4-wide part */
	xorl	%ecx, %ecx		/* i = 0 */

	/* ---- vector part: 4 doubles per iteration ---- */
.Lvec_top:
	cmpq	%rax, %rcx
	jae	.Lscalar

	vmovupd	(%rsi,%rcx,8), %ymm1	/* ymm1 = x[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1	/* ymm1 = a * x[i..i+3] */
	vmovupd	(%rdx,%rcx,8), %ymm2	/* ymm2 = y[i..i+3] */
	vaddpd	%ymm2, %ymm1, %ymm1	/* ymm1 = y[i..i+3] + a*x[i..i+3] */
	vmovupd	%ymm1, (%rdx,%rcx,8)	/* y[i..i+3] = ymm1 */

	addq	$4, %rcx
	jmp	.Lvec_top

	/* ---- scalar part: remaining n % 4 elements (also all of n if n < 4) ---- */
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone

.Lscalar_top:
	vmovsd	(%rsi,%rcx,8), %xmm1	/* x[i] */
	vmulsd	%xmm0, %xmm1, %xmm1	/* a * x[i] */
	vmovsd	(%rdx,%rcx,8), %xmm2	/* y[i] */
	vaddsd	%xmm2, %xmm1, %xmm1	/* y[i] + a*x[i] */
	vmovsd	%xmm1, (%rdx,%rcx,8)	/* y[i] = ... */

	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_top

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
