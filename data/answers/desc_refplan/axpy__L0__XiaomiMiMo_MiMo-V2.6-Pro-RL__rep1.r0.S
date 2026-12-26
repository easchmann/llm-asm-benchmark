	.file	"axpy.S"
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	/* rdi = n, rsi = x, rdx = y, xmm0 = a */

	/* ymm0 = a broadcast to all 4 lanes (low lane stays a) */
	vbroadcastsd	%xmm0, %ymm0

	/* rax = n & ~3 : end of vector part */
	movq	%rdi, %rax
	andq	$-4, %rax

	/* i = 0 */
	xorl	%ecx, %ecx

.Lvector:
	cmpq	%rax, %rcx
	jge	.Lscalar

	vmovupd	(%rsi,%rcx,8), %ymm1	/* x[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1	/* a * x[...] */
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	/* + y[...] */
	vmovupd	%ymm1, (%rdx,%rcx,8)	/* y[i..i+3] = ... */

	addq	$4, %rcx
	jmp	.Lvector

.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone

	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1	/* a * x[i] */
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	/* + y[i] */
	vmovsd	%xmm1, (%rdx,%rcx,8)		/* y[i] = ... */

	addq	$1, %rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
