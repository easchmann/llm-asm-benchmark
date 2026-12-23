/* call-id: 361597 */
/* double dot(long n, const double *x, const double *y)
 *   n  -> %rdi
 *   x  -> %rsi
 *   y  -> %rdx
 *   result -> %xmm0
 *
 * AVX/AVX2 only (no FMA, no AVX-512).
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	/* zero the four vector accumulators (VEX form clears upper 128 bits) */
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3

	xorl	%eax, %eax		/* i = 0 */

	/* ---- main loop: 16 doubles per iteration ---- */
	movq	%rdi, %rcx
	subq	$16, %rcx		/* limit = n - 16 */
	js	.Lskip16		/* n < 16 */
	.p2align 4
.L16:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm5
	vmulpd	32(%rdx,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm6
	vmulpd	64(%rdx,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm7
	vmulpd	96(%rdx,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$16, %rax
	cmpq	%rax, %rcx		/* while (i <= n-16) */
	jge	.L16
.Lskip16:

	/* ---- 4 doubles per iteration ---- */
	movq	%rdi, %rcx
	subq	$4, %rcx		/* limit = n - 4 */
	cmpq	%rax, %rcx
	jl	.Lskip4
	.p2align 4
.L4:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rax, %rcx
	jge	.L4
.Lskip4:

	/* ---- horizontal reduction of the accumulators ---- */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* ---- scalar tail (0..3 elements) ---- */
	cmpq	%rdi, %rax
	jge	.Ldone
	.p2align 4
.Ltail:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
