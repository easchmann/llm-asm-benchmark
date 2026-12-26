/*
 * syrk:  C = alpha * A * A^T + beta * C   (lower triangle of C, including the diagonal)
 *
 *   void syrk(long n, long m, double alpha, double beta,
 *             double *C, const double *A);
 *
 * System V AMD64: n = %rdi, m = %rsi, alpha = %xmm0, beta = %xmm1,
 *                 C = %rdx, A = %rcx
 *
 * Register use (10 GPRs, %rbx is callee-saved and pushed/popped):
 *   %rdi  n                         %rax  k (index into the row)
 *   %rsi  m                         %rbx  i (row index of C / A)
 *   %rcx  A (base, invariant)       %r9   vector trip count: m & ~3
 *   %rdx  &C[i][0]                  %r10  &A[j][0]
 *   %r8   &A[i][0]                  %r11  j (column index in row i of C)
 *
 * Dot product: 4-way AVX part, then a scalar tail; reduced to %xmm2[0].
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx

	testq	%rdi, %rdi		/* n >= 1 required, but stay safe */
	jle	.Ldone
	testq	%rsi, %rsi		/* m >= 1 required */
	jle	.Ldone

	movq	%rsi, %r9		/* %r9 = m & ~3 : k handled by AVX loop */
	andq	$-4, %r9

	xorl	%ebx, %ebx		/* i = 0 */

.Louter:
	movq	%rcx, %r10		/* %r10 = &A[0][0] */
	xorl	%r11d, %r11d		/* j = 0 */

.Linner:
	/* ---------------- d = A[i] . A[j] ---------------- */
	vxorpd	%ymm2, %ymm2, %ymm2	/* accumulator */
	xorl	%eax, %eax		/* k = 0 */
	cmpq	%r9, %rax
	jge	.Lreduce		/* m < 4 -> no vector part */

.Lvec:
	vmovupd	(%r8,%rax,8), %ymm3	/* unaligned: rows need not be aligned */
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%r9, %rax
	jl	.Lvec

.Lreduce:
	/* sum the four lanes of %ymm2 into %xmm2[0] */
	vextractf128 $1, %ymm2, %xmm3	/* [a2, a3] */
	vaddpd	%xmm2, %xmm3, %xmm3	/* [a0+a2, a1+a3] */
	vhaddpd	%xmm3, %xmm3, %xmm2	/* [sum, sum] */

	cmpq	%rsi, %rax		/* scalar tail for k = m&~3 .. m-1 */
	jge	.Ldot

.Ltail:
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$1, %rax
	cmpq	%rsi, %rax
	jl	.Ltail

.Ldot:
	/* C[i][j] = beta * C[i][j] + alpha * d */
	vmulsd	%xmm0, %xmm2, %xmm2		/* alpha * d */
	vmulsd	(%rdx,%r11,8), %xmm1, %xmm3	/* beta * C[i][j] */
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%r11,8)

	leaq	(%r10,%rsi,8), %r10	/* next row of A: j -> j+1 */
	incq	%r11
	cmpq	%rbx, %r11		/* j <= i  (lower triangle incl. diag) */
	jle	.Linner

	leaq	(%rdx,%rdi,8), %rdx	/* &C[i+1][0] */
	leaq	(%r8,%rsi,8), %r8	/* &A[i+1][0] */
	incq	%rbx
	cmpq	%rdi, %rbx		/* i < n */
	jl	.Louter

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section .note.GNU-stack,"",@progbits
