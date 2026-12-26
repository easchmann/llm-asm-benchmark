/* axpy: y[i] = a * x[i] + y[i],  i = 0 .. n-1
 *
 * System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx.
 * Uses AVX/AVX2 (256-bit, 4 doubles) plus scalar tail.
 */

	.text
	.globl axpy
	.type axpy, @function
	.p2align 4
axpy:
	/* Broadcast the scalar a to all four lanes of ymm0.
	   The low lane of xmm0 remains a, used by the scalar part. */
	vbroadcastsd	%xmm0, %ymm0

	xorl	%ecx, %ecx		/* i = 0 */
	movq	%rdi, %rax
	andq	$-4, %rax		/* vector end = n & ~3 */
	jmp	.Lvec_test

	.p2align 4
.Lvec_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1	/* ymm1 = x[i..i+3]   (unaligned) */
	vmulpd	%ymm0, %ymm1, %ymm1	/* ymm1 *= a          */
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	/* ymm1 += y[i..i+3] */
	vmovupd	%ymm1, (%rdx,%rcx,8)	/* y[i..i+3] = ymm1   */
	addq	$4, %rcx
.Lvec_test:
	cmpq	%rax, %rcx
	jl	.Lvec_loop

	.p2align 4
.Lscl_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	/* xmm1 = x[i]        */
	vmulsd	%xmm0, %xmm1, %xmm1	/* xmm1 *= a          */
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	/* xmm1 += y[i]  */
	vmovsd	%xmm1, (%rdx,%rcx,8)	/* y[i] = xmm1        */
	addq	$1, %rcx
	jmp	.Lscl_loop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
