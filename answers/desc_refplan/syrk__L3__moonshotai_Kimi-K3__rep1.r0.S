/* void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Computes, for the lower triangle (j <= i) only:
 *   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
 * Rows of A are contiguous, so each dot product is over contiguous memory.
 *
 * Register use:
 *   rbx = m & -4              (callee-saved: pushed/popped)
 *   r9  = &C[i][0]            (advances by 8*n per row)
 *   r8  = &A[i][0]            (advances by 8*m per row)
 *   r10 = &A[j][0]            (reset to A each row, advances by 8*m per j)
 *   rdx = i, r11 = j, rax = k
 *   ymm2 = dot-product accumulator, ymm3 = temporary
 *   xmm0 = alpha, xmm1 = beta (preserved throughout)
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		/* rbx = m rounded down to multiple of 4 */

	movq	%rdx, %r9		/* r9 = &C[0][0] */
	movq	%rcx, %r8		/* r8 = &A[0][0] */
	xorl	%edx, %edx		/* i = 0 (rdx reused as i) */

.Li_loop:
	cmpq	%rdi, %rdx
	jge	.Ldone			/* while (i < n) */

	movq	%rcx, %r10		/* r10 = &A[0][0] */
	xorl	%r11d, %r11d		/* j = 0 */

.Lj_loop:
	cmpq	%rdx, %r11
	jg	.Lj_done		/* while (j <= i), lower triangle only */

	/* ---- dot product d = sum_{k<m} A[i][k]*A[j][k] ---- */
	vxorpd	%ymm2, %ymm2, %ymm2	/* 4-lane accumulator = 0 */
	xorl	%eax, %eax		/* k = 0 */

.Lvec_loop:
	cmpq	%rbx, %rax
	jge	.Lvec_done		/* while (k < (m & -4)) */
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvec_loop
.Lvec_done:

	/* horizontal sum of ymm2 -> scalar in low 64 bits of xmm2 */
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	/* lane0+lane2, lane1+lane3 */
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2	/* total in xmm2[0] */

	/* scalar tail: k from (m & -4) to m-1 (also handles m < 4) */
.Ltail_loop:
	cmpq	%rsi, %rax
	jge	.Ltail_done		/* while (k < m) */
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Ltail_loop
.Ltail_done:

	/* C[i][j] = beta * C[i][j] + alpha * d */
	vmulsd	%xmm2, %xmm0, %xmm2		/* alpha * d */
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3	/* beta * C[i][j] */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10	/* next A row j */
	incq	%r11			/* j++ */
	jmp	.Lj_loop

.Lj_done:
	leaq	(%r9,%rdi,8), %r9	/* next C row */
	leaq	(%r8,%rsi,8), %r8	/* next A row i */
	incq	%rdx			/* i++ */
	jmp	.Li_loop

.Ldone:
	popq	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk
