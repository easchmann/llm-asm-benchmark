/* atax: y = A^T * (A*x)   (with tmp[i] = row_i(A) . x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * AVX/AVX2 only (no FMA, no AVX-512).
 */
	.text
	.globl atax
	.type atax, @function
atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rsi, %r10
	andq	$-4, %r10		/* r10 = n4 = n & ~3 */

/* ---------------- y[0..n-1] = 0 ---------------- */
	vxorpd	%xmm0, %xmm0, %xmm0	/* zeroes full ymm0 */
	xorq	%rax, %rax
	testq	%r10, %r10
	jz	.Lz2
.Lz1:
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lz1
.Lz2:
	cmpq	%rsi, %rax
	jge	.Lz3
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lz2
.Lz3:
	movq	%rsi, %rbx
	shlq	$3, %rbx		/* rbx = row stride in bytes */
	movq	%rdi, %r11		/* rows remaining */

/* ================ 4 rows at a time ================ */
.Lr4:
	cmpq	$4, %r11
	jl	.Lr1
	leaq	(%rdx,%rbx), %r12	/* row i+1 */
	leaq	(%r12,%rbx), %r13	/* row i+2 */
	leaq	(%r13,%rbx), %r14	/* row i+3 */

	/* ---- pass 1: four dot products with x ---- */
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	xorq	%rax, %rax
	testq	%r10, %r10
	jz	.Lr4dr
.Lr4d:
	vmovupd	(%rcx,%rax,8), %ymm0
	vmulpd	(%rdx,%rax,8), %ymm0, %ymm1
	vmulpd	(%r12,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm1, %ymm4, %ymm4
	vmulpd	(%r13,%rax,8), %ymm0, %ymm3
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	(%r14,%rax,8), %ymm0, %ymm1
	vaddpd	%ymm3, %ymm6, %ymm6
	vaddpd	%ymm1, %ymm7, %ymm7
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lr4d
.Lr4dr:
	/* horizontal reductions -> xmm8..xmm11 */
	vextractf128 $1, %ymm4, %xmm0
	vaddpd	%xmm0, %xmm4, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm8

	vextractf128 $1, %ymm5, %xmm0
	vaddpd	%xmm0, %xmm5, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm9

	vextractf128 $1, %ymm6, %xmm0
	vaddpd	%xmm0, %xmm6, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm10

	vextractf128 $1, %ymm7, %xmm0
	vaddpd	%xmm0, %xmm7, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm11

	/* scalar tail of the dot products */
.Lr4ds:
	cmpq	%rsi, %rax
	jge	.Lr4de
	vmovsd	(%rcx,%rax,8), %xmm0
	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm8, %xmm8
	vmovsd	(%r12,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm9, %xmm9
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm10, %xmm10
	vmovsd	(%r14,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm11, %xmm11
	incq	%rax
	jmp	.Lr4ds
.Lr4de:
	vmovsd	%xmm8,   (%r9)
	vmovsd	%xmm9,  8(%r9)
	vmovsd	%xmm10, 16(%r9)
	vmovsd	%xmm11, 24(%r9)

	vbroadcastsd %xmm8,  %ymm12
	vbroadcastsd %xmm9,  %ymm13
	vbroadcastsd %xmm10, %ymm14
	vbroadcastsd %xmm11, %ymm15

	/* ---- pass 2: y += A_i^T * tmp_i for the 4 rows ---- */
	xorq	%rax, %rax
	testq	%r10, %r10
	jz	.Lr4at
.Lr4a:
	vmovupd	(%r8,%rax,8), %ymm0
	vmulpd	(%rdx,%rax,8), %ymm12, %ymm1
	vmulpd	(%r12,%rax,8), %ymm13, %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	(%r13,%rax,8), %ymm14, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	(%r14,%rax,8), %ymm15, %ymm1
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lr4a
.Lr4at:
	cmpq	%rsi, %rax
	jge	.Lr4ae
	vmovsd	(%r8,%rax,8), %xmm0
	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r12,%rax,8), %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r13,%rax,8), %xmm1
	vmulsd	%xmm10, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r14,%rax,8), %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lr4at
.Lr4ae:
	leaq	(%r14,%rbx), %rdx	/* advance to row i+4 */
	addq	$32, %r9
	subq	$4, %r11
	jmp	.Lr4

/* ================ remaining rows, one at a time ================ */
.Lr1:
	testq	%r11, %r11
	jz	.Ldone

	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	xorq	%rax, %rax
	testq	%r10, %r10
	jz	.Lr1dr
.Lr1d:
	vmovupd	(%rdx,%rax,8), %ymm0
	vmulpd	(%rcx,%rax,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lr1d
.Lr1dr:
	vextractf128 $1, %ymm4, %xmm0
	vaddpd	%xmm0, %xmm4, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm8
.Lr1ds:
	cmpq	%rsi, %rax
	jge	.Lr1de
	vmovsd	(%rcx,%rax,8), %xmm0
	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm8, %xmm8
	incq	%rax
	jmp	.Lr1ds
.Lr1de:
	vmovsd	%xmm8, (%r9)
	vbroadcastsd %xmm8, %ymm12

	xorq	%rax, %rax
	testq	%r10, %r10
	jz	.Lr1at
.Lr1a:
	vmovupd	(%r8,%rax,8), %ymm0
	vmulpd	(%rdx,%rax,8), %ymm12, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lr1a
.Lr1at:
	cmpq	%rsi, %rax
	jge	.Lr1ae
	vmovsd	(%r8,%rax,8), %xmm0
	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lr1at
.Lr1ae:
	addq	%rbx, %rdx
	addq	$8, %r9
	decq	%r11
	jnz	.Lr1

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
