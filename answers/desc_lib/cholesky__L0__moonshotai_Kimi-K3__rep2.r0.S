	.text
	.globl	cholesky
	.type	cholesky, @function

/* long cholesky(long n, double *A)
 *   rdi = n, rsi = A (row-major n x n, element (i,j) at A[i*n + j])
 *   returns 0 on success, or j+1 if pivot at column j is not > 0.
 *
 * Register use:
 *   rbx = j
 *   r12 = &A[j*n]          (pivot row base)
 *   r13 = i
 *   r14 = &A[i*n]          (current row base inside the i-loop)
 *   r15 = 8*n              (row stride in bytes)
 *   rcx = k
 *   xmm0 = d (the pivot), xmm1..xmm3 = scratch
 */
cholesky:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15
	shlq	$3, %r15		/* r15 = row stride = 8*n */
	movq	%rsi, %r12		/* r12 = &A[0] = &A[j*n] for j = 0 */
	xorl	%ebx, %ebx		/* j = 0 */

.Louter:
	cmpq	%rdi, %rbx
	jge	.Lret0			/* j >= n: done, return 0 */

	/* d = A[j*n + j] */
	movsd	(%r12,%rbx,8), %xmm0

	/* for (k = 0; k < j; k++) d -= A[j*n+k] * A[j*n+k]; */
	xorl	%ecx, %ecx		/* k = 0 */
.Ldiag:
	cmpq	%rbx, %rcx
	jge	.Ldiag_done
	movsd	(%r12,%rcx,8), %xmm1	/* A[j*n+k] */
	mulsd	%xmm1, %xmm1		/* squared */
	subsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Ldiag
.Ldiag_done:

	/* if (!(d > 0.0)) return j+1;
	 * ucomisd: d>0 -> CF=0,ZF=0; d==0 -> ZF=1; d<0 -> CF=1; NaN -> ZF=CF=1.
	 * jbe covers every failing case (including NaN). */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lfail

	sqrtsd	%xmm0, %xmm0		/* d = sqrt(d) */
	movsd	%xmm0, (%r12,%rbx,8)	/* A[j*n+j] = d */

	leaq	1(%rbx), %r13		/* i = j + 1 */
	leaq	(%r12,%r15), %r14	/* r14 = &A[i*n] */
.Li:
	cmpq	%rdi, %r13
	jge	.Li_done		/* i >= n: next j */

	/* s = A[i*n + j] */
	movsd	(%r14,%rbx,8), %xmm2

	/* for (k = 0; k < j; k++) s -= A[i*n+k] * A[j*n+k]; */
	xorl	%ecx, %ecx		/* k = 0 */
.Lk:
	cmpq	%rbx, %rcx
	jge	.Lk_done
	movsd	(%r14,%rcx,8), %xmm3	/* A[i*n+k] */
	mulsd	(%r12,%rcx,8), %xmm3	/* * A[j*n+k] */
	subsd	%xmm3, %xmm2
	incq	%rcx
	jmp	.Lk
.Lk_done:

	divsd	%xmm0, %xmm2		/* s / d */
	movsd	%xmm2, (%r14,%rbx,8)	/* A[i*n+j] = s / d */

	incq	%r13
	addq	%r15, %r14		/* advance to next row */
	jmp	.Li
.Li_done:
	incq	%rbx
	addq	%r15, %r12		/* advance pivot row */
	jmp	.Louter

.Lret0:
	xorl	%eax, %eax		/* return 0 */
	jmp	.Lepi
.Lfail:
	leaq	1(%rbx), %rax		/* return j + 1 */
.Lepi:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
