/* long cholesky(long n, double *A)
 * rdi = n, rsi = A
 * Returns 0 on success, or j+1 if the pivot at column j is not positive.
 *
 * Register use (all caller-saved, so no callee-saved spills are needed):
 *   r8   = n
 *   r9   = A (base)
 *   rcx  = j (outer column index)
 *   r10  = i (row index)
 *   r11  = k (inner index)
 *   rdx  = pointer to row j
 *   rsi  = pointer to row i
 *   rax  = scratch for index arithmetic
 *   xmm0 = accumulator, xmm1 = scratch, xmm2 = zero, xmm3 = sqrt(d)
 */

	.text
	.globl	cholesky
	.type	cholesky, @function

cholesky:
	movq	%rdi, %r8			/* n */
	movq	%rsi, %r9			/* A */
	xorl	%ecx, %ecx			/* j = 0 */

.Louter_j:
	cmpq	%r8, %rcx
	jge	.Ldone_ok

	/* rdx = &A[j][0] */
	movq	%rcx, %rax
	imulq	%r8, %rax
	leaq	(%r9,%rax,8), %rdx

	/* sum = sum over k<j of A[j][k]^2 */
	xorpd	%xmm0, %xmm0
	xorl	%r11d, %r11d			/* k = 0 */
.Lsum_loop:
	cmpq	%rcx, %r11
	jge	.Lsum_done
	movsd	(%rdx,%r11,8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%r11
	jmp	.Lsum_loop
.Lsum_done:

	/* d = A[j][j] - sum */
	movsd	(%rdx,%rcx,8), %xmm1
	subsd	%xmm0, %xmm1

	/* if not (d > 0), fail; also catches NaN */
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1
	jbe	.Lfail

	/* s = sqrt(d); A[j][j] = s */
	sqrtsd	%xmm1, %xmm1
	movapd	%xmm1, %xmm3
	movsd	%xmm1, (%rdx,%rcx,8)

	/* for i = j+1 .. n-1 */
	leaq	1(%rcx), %r10
.Lrow_loop:
	cmpq	%r8, %r10
	jge	.Lrow_done

	/* rsi = &A[i][0] */
	movq	%r10, %rax
	imulq	%r8, %rax
	leaq	(%r9,%rax,8), %rsi

	/* dot = sum over k<j of A[i][k] * A[j][k] */
	xorpd	%xmm0, %xmm0
	xorl	%r11d, %r11d
.Ldot_loop:
	cmpq	%rcx, %r11
	jge	.Ldot_done
	movsd	(%rsi,%r11,8), %xmm1
	mulsd	(%rdx,%r11,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%r11
	jmp	.Ldot_loop
.Ldot_done:

	/* A[i][j] = (A[i][j] - dot) / s */
	movsd	(%rsi,%rcx,8), %xmm1
	subsd	%xmm0, %xmm1
	divsd	%xmm3, %xmm1
	movsd	%xmm1, (%rsi,%rcx,8)

	incq	%r10
	jmp	.Lrow_loop
.Lrow_done:

	incq	%rcx
	jmp	.Louter_j

.Ldone_ok:
	xorl	%eax, %eax
	ret

.Lfail:
	leaq	1(%rcx), %rax
	ret

	.size	cholesky, .-cholesky

	.section	.note.GNU-stack,"",@progbits
