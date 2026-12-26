/* dot.S — double dot(long n, const double *x, const double *y)
 * System V AMD64, GNU assembler, AT&T syntax.
 * Returns in xmm0: sum_i x[i]*y[i].
 * Uses AVX (256-bit) with 4 accumulators. No AVX-512, no FMA, no calls.
 */
	.text
	.globl	dot
	.type	dot, @function
dot:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	movq	%rdi, %rbx		/* rbx = n */
	movq	%rsi, %r12		/* r12 = x */
	movq	%rdx, %r13		/* r13 = y */

	/* zero all accumulators */
	vpxor	%xmm8,  %xmm8,  %xmm8
	vpxor	%xmm9,  %xmm9,  %xmm9
	vpxor	%xmm10, %xmm10, %xmm10
	vpxor	%xmm11, %xmm11, %xmm11
	vpxor	%xmm15, %xmm15, %xmm15	/* scalar-tail accumulator */

	/* ---- main loop: 32 doubles (4 x 256-bit) per iteration ---- */
.Lvec32:
	cmpq	$32, %rbx
	jb	.Lvec8
	vmovupd	  0(%r12), %ymm0
	vmovupd	 32(%r12), %ymm1
	vmovupd	 64(%r12), %ymm2
	vmovupd	 96(%r12), %ymm3
	vmulpd	  0(%r13), %ymm0, %ymm0
	vmulpd	 32(%r13), %ymm1, %ymm1
	vmulpd	 64(%r13), %ymm2, %ymm2
	vmulpd	 96(%r13), %ymm3, %ymm3
	vaddpd	%ymm0,  %ymm8,  %ymm8
	vaddpd	%ymm1,  %ymm9,  %ymm9
	vaddpd	%ymm2,  %ymm10, %ymm10
	vaddpd	%ymm3,  %ymm11, %ymm11
	addq	$128, %r12
	addq	$128, %r13
	subq	$32, %rbx
	jmp	.Lvec32

	/* ---- mid loop: 8 doubles per iteration ---- */
.Lvec8:
	cmpq	$8, %rbx
	jb	.Ltail
	vmovupd	(%r12), %ymm0
	vmulpd	(%r13), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm8, %ymm8
	addq	$64, %r12
	addq	$64, %r13
	subq	$8, %rbx
	jmp	.Lvec8

	/* ---- scalar tail: remaining 0..7 elements ---- */
.Ltail:
	testq	%rbx, %rbx
	jz	.Ldone
.Ltail_loop:
	vmovsd	(%r12), %xmm1
	vmulsd	(%r13), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm15, %xmm15
	addq	$8, %r12
	addq	$8, %r13
	decq	%rbx
	jnz	.Ltail_loop

	/* ---- horizontal reduction of the vector accumulators ---- */
.Ldone:
	vaddpd	%ymm9,  %ymm8,  %ymm8
	vaddpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm8,  %ymm8
	vextractf128 $1, %ymm8, %xmm0
	vaddpd	%xmm0, %xmm8, %xmm8
	vpermilpd $1, %xmm8, %xmm0
	vaddsd	%xmm0, %xmm8, %xmm0
	vaddsd	%xmm15, %xmm0, %xmm0

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	dot, .-dot
	.section .note.GNU-stack,"",@progbits
