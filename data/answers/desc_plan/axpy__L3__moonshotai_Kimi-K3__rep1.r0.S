/* axpy:	y[i] += a * x[i]	for i in [0, n)
 *
 * System V AMD64 calling convention:
 *   %rdi  = n (long)
 *   %xmm0 = a (double)
 *   %rsi  = x (const double *)
 *   %rdx  = y (double *)
 *
 * Leaf function; uses only caller-saved registers (%rax, %rcx,
 * %xmm0/%ymm0, %ymm1/%xmm1).  Alignment is not assumed; indices
 * stay within [0, n): vector loop covers [0, n & -4), tail the rest.
 */
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm0		/* ymm0 = [a, a, a, a] (AVX2 form) */
	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n rounded down to a multiple of 4 */
	xorl	%ecx, %ecx			/* rcx = i = 0 */

	cmpq	%rax, %rcx
	jge	.Ltail_setup			/* skip vector loop if n < 4 */

.Lvec_loop:					/* process 4 doubles per iteration */
	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1		/* ymm1 = a * x[i..i+3] */
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	/* ymm1 = a*x[i..i+3] + y[i..i+3] */
	vmovupd	%ymm1, (%rdx,%rcx,8)		/* y[i..i+3] = sum (32-byte stride) */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvec_loop

.Ltail_setup:					/* rcx == n & -4 here */
	cmpq	%rdi, %rcx
	jge	.Ldone				/* tail has n mod 4 (0..3) iterations */

.Ltail_loop:					/* process 1 double per iteration */
	vmovsd	(%rsi,%rcx,8), %xmm1		/* xmm1 = x[i] */
	vmulsd	%xmm1, %xmm0, %xmm1		/* xmm1 = a * x[i] */
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	/* xmm1 = a*x[i] + y[i] */
	vmovsd	%xmm1, (%rdx,%rcx,8)		/* y[i] = sum (8-byte stride) */
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jl	.Ltail_loop

.Ldone:
	vzeroupper				/* clear dirty ymm upper lanes */
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
