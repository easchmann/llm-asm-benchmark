/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * Computes on the lower triangle of C (j <= i):
 *        C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k]*A[j][k]
 *
 * System V AMD64:  n = %rdi, m = %rsi, alpha = %xmm0, beta = %xmm1,
 *                  C = %rdx, A = %rcx
 *
 * Register use:
 *   %rdi  n                        %rbx  i  (row of C / A)
 *   %rsi  m                        %rax  k  (index along the row)
 *   %rcx  A (base, invariant)      %r9   v  = m & ~3   (AVX trip count)
 *   %rdx  &C[i][0]                 %r12  v2 = m & ~7   (8-block trip count)
 *   %r8   &A[i][0]                 %r10  &A[j][0]
 *   %r11  j
 *   %xmm0 alpha, %xmm1 beta
 *   %ymm2/%ymm3/%ymm4  dot-product accumulators / temporaries
 *
 * m,n >= 1 guaranteed; the code still guards n<=0 / m<=0 safely.
 * All vector loads are unaligned (vmovupd) and use AVX only.
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%r12

	testq	%rdi, %rdi		/* n >= 1 guaranteed, stay safe */
	jle	.Ldone
	testq	%rsi, %rsi		/* m >= 1 guaranteed, stay safe */
	jle	.Ldone

	movq	%rsi, %r9
	andq	$-4, %r9		/* r9  = m & ~3  : k handled by AVX */
	movq	%r9, %r12
	andq	$-8, %r12		/* r12 = m & ~7  : k handled 8 at a time */

	movq	%rcx, %r8		/* %-row pointer: &A[i][0], i = 0  (FIX) */
	xorl	%ebx, %ebx		/* i = 0 */

.Louter:
	movq	%rcx, %r10		/* r10 = &A[0][0], j = 0 */
	xorl	%r11d, %r11d

.Linner:
	/* ------------------- d = A[i] . A[j] ------------------- */
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%eax, %eax		/* k = 0 */
	cmpq	%r12, %rax
	jge	.Lvec4			/* m < 8 -> skip the 8-block loop */

.Lvec8:
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	32(%r8,%rax,8), %ymm3
	vmulpd	32(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	addq	$8, %rax
	cmpq	%r12, %rax
	jl	.Lvec8

.Lvec4:
	vaddpd	%ymm4, %ymm2, %ymm2	/* merge the two accumulators */
	cmpq	%r9, %rax
	jge	.Lreduce		/* nothing left of the vector part */

	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax

.Lreduce:
	/* sum the four lanes of %ymm2 into %xmm2[0] */
	vextractf128 $1, %ymm2, %xmm3		/* [a2, a3] */
	vaddpd	%xmm2, %xmm3, %xmm3		/* [a0+a2, a1+a3] */
	vhaddpd	%xmm3, %xmm3, %xmm2		/* [sum, sum] */

	/* ------------------- scalar tail ------------------- */
	cmpq	%rsi, %rax
	jge	.Lstore

.Ltail:
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$1, %rax
	cmpq	%rsi, %rax
	jl	.Ltail

.Lstore:
	/* C[i][j] = beta * C[i][j] + alpha * d */
	vmulsd	%xmm0, %xmm2, %xmm2		/* alpha * d */
	vmulsd	(%rdx,%r11,8), %xmm1, %xmm3	/* beta * C[i][j] */
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%r11,8)

	leaq	(%r10,%rsi,8), %r10		/* next row of A: j -> j+1 */
	incq	%r11
	cmpq	%rbx, %r11			/* j <= i : lower triangle incl. diagonal */
	jle	.Linner

	leaq	(%rdx,%rdi,8), %rdx		/* &C[i+1][0] */
	leaq	(%r8,%rsi,8), %r8		/* &A[i+1][0] */
	incq	%rbx
	cmpq	%rdi, %rbx			/* i < n */
	jl	.Louter

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section .note.GNU-stack,"",@progbits
