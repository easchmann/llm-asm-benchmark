/*
 *  void bicg(long m, long n, const double *A,
 *            double *s, double *q, const double *p, const double *r)
 *
 *  A is an n x m row-major matrix:  A(i, j) = A[i*m + j]
 *
 *  s = A^T * r     (s, p have m elements)
 *  q = A   * p     (q, r have n elements)
 *
 *  Loop structure: one pass over the rows of A.  For every row i
 *      q[i]  = sum_j A(i,j) * p[j]              (vector accumulator, 4 ymm lanes)
 *      s[j] += A(i,j) * r[i]   for all j        (yMM update in memory)
 *
 *  Only SSE2 / AVX (VEX encoded) instructions are used.
 *  System V AMD64 ABI: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r
 */

	.text
	.globl	bicg
	.type	bicg, @function
	.p2align	4
bicg:
	movq	8(%rsp), %rax		/* 7th argument: r */
	pushq	%rbx
	pushq	%r12
	movq	%rax, %rbx		/* rbx = &r[0], advances with the rows */
	movq	%rdi, %r12		/* r12 = m (kept for the whole call) */

	/* ---------------------------------------------------------- */
	/*  s[j] = 0.0   for j = 0 .. m-1                              */
	/* ---------------------------------------------------------- */
	movq	%rcx, %rdi		/* rdi = &s[j] */
	movq	%r12, %rax		/* rax = m */
	vpxor	%ymm0, %ymm0, %ymm0
.Lzero_vec:
	cmpq	$4, %rax
	jb	.Lzero_tail
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rax
	jmp	.Lzero_vec
.Lzero_tail:
	testq	%rax, %rax
	jz	.Lzero_done
.Lzero_s:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rax
	jnz	.Lzero_s
.Lzero_done:

	testq	%rsi, %rsi
	jz	.Lexit

	/* ---------------------------------------------------------- */
	/*  Outer loop over the rows i = 0 .. n-1                      */
	/* ---------------------------------------------------------- */
.Lrow:
	vbroadcastsd	(%rbx), %ymm0		/* ymm0 = r[i] in all 4 lanes */

	vxorpd	%ymm1, %ymm1, %ymm1		/* q accumulators (4 lanes each) */
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%xmm13, %xmm13, %xmm13		/* scalar tail accumulator for q[i] */

	movq	%rcx, %rdi			/* rdi -> s[j] */
	movq	%r9, %r10			/* r10 -> p[j] */
	movq	%r12, %r11			/* r11 = elements left in this row */
	/* rdx -> A(i, 0) and ends up at A(i+1, 0) */

	/* ---- main vector loop: 16 doubles (4 ymm chunks) per pass ---- */
.Lvec:
	cmpq	$16, %r11
	jb	.Lvec4

	vmovupd	(%rdx), %ymm5
	vmovupd	(%r10), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1		/* q partial, chunk 0 */
	vmulpd	%ymm0, %ymm5, %ymm5
	vmovupd	(%rdi), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%rdi)			/* s[j..j+3] += A*r[i] */

	vmovupd	32(%rdx), %ymm5
	vmovupd	32(%r10), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2		/* q partial, chunk 1 */
	vmulpd	%ymm0, %ymm5, %ymm5
	vmovupd	32(%rdi), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, 32(%rdi)

	vmovupd	64(%rdx), %ymm5
	vmovupd	64(%r10), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3		/* q partial, chunk 2 */
	vmulpd	%ymm0, %ymm5, %ymm5
	vmovupd	64(%rdi), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, 64(%rdi)

	vmovupd	96(%rdx), %ymm5
	vmovupd	96(%r10), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4		/* q partial, chunk 3 */
	vmulpd	%ymm0, %ymm5, %ymm5
	vmovupd	96(%rdi), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, 96(%rdi)

	addq	$64, %rdx
	addq	$64, %r10
	addq	$64, %rdi
	subq	$16, %r11
	jmp	.Lvec

	/* ---- remaining full vectors: 4 doubles per pass ---- */
.Lvec4:
	cmpq	$4, %r11
	jb	.Ltail

	vmovupd	(%rdx), %ymm5
	vmovupd	(%r10), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm5, %ymm5
	vmovupd	(%rdi), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%rdi)

	addq	$32, %rdx
	addq	$32, %r10
	addq	$32, %rdi
	subq	$4, %r11
	jmp	.Lvec4

	/* ---- scalar tail: 0 .. 3 doubles ---- */
.Ltail:
	testq	%r11, %r11
	jz	.Lhsum
.Ltail1:
	vmovsd	(%rdx), %xmm5			/* a = A(i,j) */
	vmovsd	(%r10), %xmm6			/* p[j] */
	vmulsd	%xmm6, %xmm5, %xmm6
	vaddsd	%xmm6, %xmm13, %xmm13		/* q partial (scalar) */

	vmovsd	(%rbx), %xmm7			/* r[i] */
	vmulsd	%xmm5, %xmm7, %xmm7		/* a * r[i] */
	vmovsd	(%rdi), %xmm8			/* s[j] */
	vaddsd	%xmm7, %xmm8, %xmm8
	vmovsd	%xmm8, (%rdi)			/* s[j] += a*r[i] */

	addq	$8, %rdx
	addq	$8, %r10
	addq	$8, %rdi
	decq	%r11
	jnz	.Ltail1

	/* ---- horizontal sum of the q partials -> q[i] ---- */
.Lhsum:
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vpermilpd	$1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm13, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8)			/* q[i] = ... */

	addq	$8, %rbx			/* r   -> &r[i+1] */
	addq	$8, %r8				/* q   -> &q[i+1] */
	/* rdx already points at the beginning of row i+1 */
	decq	%rsi
	jnz	.Lrow

.Lexit:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
