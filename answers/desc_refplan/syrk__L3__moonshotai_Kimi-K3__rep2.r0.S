/* void syrk(long n, long m, double alpha, double beta,
             double *C, const double *A)
 *
 * C = beta*C + alpha*A*A^T, updating only the lower triangle (j <= i).
 *
 * Arguments (System V):
 *   rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
 *
 * Register use inside:
 *   rbx = m & -4 (vector length); r9  = current C row pointer
 *   rdx = i; r8 = &A[i][0]; r10 = &A[j][0]; r11 = j; rax = k
 *   ymm2 = dot-product accumulator, ymm3 = scratch
 *   xmm0/xmm1 keep alpha/beta throughout
 */
	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx			/* save callee-saved register */
	movq	%rsi, %rbx
	andq	$-4, %rbx		/* rbx = m rounded down to a multiple of 4 */

	movq	%rdx, %r9		/* r9 = &C[0][0] (row i of C) */
	movq	%rcx, %r8		/* r8 = &A[0][0] (row i of A) */
	xorl	%edx, %edx		/* rdx = i = 0 */

.Louter:
	movq	%rcx, %r10		/* r10 = &A[0][0] (row j of A) */
	xorl	%r11d, %r11d		/* r11 = j = 0 */

.Linner:
	/* d = sum_{k=0}^{m-1} A[i][k] * A[j][k] */
	vxorpd	%ymm2, %ymm2, %ymm2	/* 4-lane accumulator = 0 */
	xorl	%eax, %eax		/* k = 0 */
.Lkvec:
	cmpq	%rbx, %rax
	jge	.Lkvec_end		/* while k < (m & -4) */
	vmovupd	(%r8,%rax,8), %ymm3	/* load A[i][k..k+3] */
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3 /* times A[j][k..k+3] */
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lkvec
.Lkvec_end:
	/* horizontal sum: ymm2 -> scalar in xmm2[0] */
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	/* lane0+lane2, lane1+lane3 */
	vhaddpd	%xmm2, %xmm2, %xmm2	/* total in low double */
.Lkscalar:
	cmpq	%rsi, %rax
	jge	.Lkscalar_end		/* while k < m (tail) */
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$1, %rax
	jmp	.Lkscalar
.Lkscalar_end:
	/* C[i][j] = beta * C[i][j] + alpha * d */
	vmulsd	%xmm0, %xmm2, %xmm2		/* alpha * d */
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3	/* beta * C[i][j] */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r11,8)		/* store lower-triangle entry */

	leaq	(%r10,%rsi,8), %r10	/* A row j += m doubles */
	addq	$1, %r11		/* j++ */
	cmpq	%rdx, %r11
	jle	.Linner			/* repeat while j <= i */

	leaq	(%r9,%rdi,8), %r9	/* C row += n doubles */
	leaq	(%r8,%rsi,8), %r8	/* A row i += m doubles */
	addq	$1, %rdx		/* i++ */
	cmpq	%rdi, %rdx
	jl	.Louter			/* repeat while i < n */

	popq	%rbx			/* restore callee-saved register */
	vzeroupper
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
