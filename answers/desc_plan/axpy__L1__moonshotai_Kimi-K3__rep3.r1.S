/* axpy: y[i] <- a * x[i] + y[i] for i in [0, n)
 *
 * System V AMD64 ABI:
 *   rdi  = n        (long)
 *   xmm0 = a        (double)
 *   rsi  = x        (const double *)
 *   rdx  = y        (double *, in/out)
 *
 * Uses AVX/AVX2 (256-bit, 4 doubles/vector). No FMA (not allowed).
 * Only caller-saved registers are touched: no stack frame needed.
 */

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	/* ymm0 = broadcast of a; xmm0 keeps the scalar a for the tail */
	vbroadcastsd	%xmm0, %ymm0

	/* rcx = n4  = n & -4   (bound of the 4-wide loop) */
	movq	%rdi, %rcx
	andq	$-4, %rcx
	/* r8  = n16 = n & -16  (bound of the 16-wide unrolled loop) */
	movq	%rdi, %r8
	andq	$-16, %r8
	/* rax = i = 0 */
	xorl	%eax, %eax

	/* ---- Loop A: 16 elements per iteration, i in [0, n16) ---- */
	cmpq	%r8, %rax
	jae	.LcheckB
.LloopA:
	vmovupd	(%rsi,%rax,8), %ymm1
	vmovupd	32(%rsi,%rax,8), %ymm3
	vmovupd	64(%rsi,%rax,8), %ymm5
	vmovupd	96(%rsi,%rax,8), %ymm7
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm5, %ymm5
	vmulpd	%ymm0, %ymm7, %ymm7
	vmovupd	(%rdx,%rax,8), %ymm2
	vmovupd	32(%rdx,%rax,8), %ymm4
	vmovupd	64(%rdx,%rax,8), %ymm6
	vmovupd	96(%rdx,%rax,8), %ymm8
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm8, %ymm7, %ymm7
	vmovupd	%ymm1, (%rdx,%rax,8)
	vmovupd	%ymm3, 32(%rdx,%rax,8)
	vmovupd	%ymm5, 64(%rdx,%rax,8)
	vmovupd	%ymm7, 96(%rdx,%rax,8)
	addq	$16, %rax
	cmpq	%r8, %rax
	jb	.LloopA

	/* ---- Loop B: 4 elements per iteration, i in [n16, n4) ---- */
.LcheckB:
	cmpq	%rcx, %rax
	jae	.LcheckC
.LloopB:
	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdx,%rax,8), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.LloopB

	/* ---- Loop C: scalar tail, i in [n4, n), at most 3 elements ---- */
.LcheckC:
	cmpq	%rdi, %rax
	jae	.Ldone
.LloopC:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdx,%rax,8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.LloopC

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
