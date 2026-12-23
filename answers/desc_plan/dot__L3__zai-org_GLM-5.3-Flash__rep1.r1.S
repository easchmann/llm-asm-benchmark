/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64, GNU assembler (AT&T syntax).
 * AVX (256-bit) for the main loop, scalar SSE/VEX for the tail.
 * No stack frame, no calls, no callee-saved registers touched.
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	/* n = RDI, x = RSI, y = RDX */

	vxorpd	%xmm0, %xmm0, %xmm0	/* zero vector accumulator (YMM0) */
	vxorpd	%xmm2, %xmm2, %xmm2	/* zero scalar tail accumulator */

.Lvector_loop:
	cmp	$4, %rdi
	jb	.Ltail			/* fewer than 4 elements remain */

	vmovupd	(%rsi), %ymm1		/* x[i..i+3] */
	vmovupd	(%rdx), %ymm3		/* y[i..i+3] */
	vmulpd	%ymm3, %ymm1, %ymm1	/* elementwise products */
	vaddpd	%ymm1, %ymm0, %ymm0	/* accumulate */

	add	$32, %rsi
	add	$32, %rdx
	sub	$4, %rdi
	jmp	.Lvector_loop

.Ltail:
	test	%rdi, %rdi
	jz	.Lreduce

	vmovsd	(%rsi), %xmm1		/* x[i] */
	vmulsd	(%rdx), %xmm1, %xmm1	/* x[i] * y[i] */
	vaddsd	%xmm1, %xmm2, %xmm2	/* accumulate tail sum */

	add	$8, %rsi
	add	$8, %rdx
	sub	$1, %rdi
	jnz	.Ltail

.Lreduce:
	/* Horizontal reduction of YMM0: lanes a0 a1 a2 a3 */
	vextractf128	$1, %ymm0, %xmm1	/* xmm1 = {a2, a3} */
	addpd	%xmm0, %xmm1		/* xmm1 = {a0+a2, a1+a3} */

	vmovapd	%xmm1, %xmm4
	unpckhpd %xmm1, %xmm4		/* xmm4 = {a1+a3, a1+a3} */
	addsd	%xmm1, %xmm4		/* xmm4 = a0+a1+a2+a3 */

	addsd	%xmm2, %xmm4		/* add scalar tail sum */
	vmovapd	%xmm4, %xmm0		/* result in XMM0 (low double) */

	vzeroupper
	ret
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
