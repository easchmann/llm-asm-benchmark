/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64: n = rdi, x = rsi, y = rdx; result returned in xmm0.
 * Uses AVX only (no FMA, no AVX-512). Leaf function; touches only
 * caller-saved registers, so no prologue/epilogue is needed.
 *
 * Strategy: 4 independent 256-bit accumulators, 16 elements per main
 * iteration; a 4-wide vector cleanup loop; tree reduction to a scalar;
 * then a scalar tail for the final 0-3 elements.
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	/* zero the four partial-sum accumulators */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	/* i = 0 */
	xorl	%eax, %eax

	/* rcx = n & -16  (bound of main loop) */
	movq	%rdi, %rcx
	andq	$-16, %rcx

	/* r8 = n & -4  (bound of vector cleanup loop) */
	movq	%rdi, %r8
	andq	$-4, %r8

	/* ---- Loop A: 16 elements per iteration -------------------- */
	jmp	.LchkA
.LloopA:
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
.LchkA:
	cmpq	%rcx, %rax
	jl	.LloopA

	/* ---- Loop B: 4 elements per iteration (at most 3 trips) --- */
	jmp	.LchkB
.LloopB:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
.LchkB:
	cmpq	%r8, %rax
	jl	.LloopB

	/* ---- Reduce 4 accumulators to one scalar in xmm0 ---------- */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm1	/* high half -> xmm1 */
	vaddpd	%xmm1, %xmm0, %xmm0		/* 256 -> 128       */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* high double -> low lane */
	vaddsd	%xmm1, %xmm0, %xmm0		/* 128 -> scalar    */

	/* ---- Loop C: scalar tail (n & 3 iterations) --------------- */
	jmp	.LchkC
.LloopC:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rax
.LchkC:
	cmpq	%rdi, %rax
	jl	.LloopC

	vzeroupper
	ret
	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
