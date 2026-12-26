/* long cholesky(long n, double *A)
 *
 *   rdi = n, rsi = A  (row-major n x n matrix, lower triangle used)
 *
 * On success returns 0 and the lower triangle of A contains L with A = L*L^T.
 * On failure returns k+1, where k is the smallest index such that the
 * leading (k+1) x (k+1) principal submatrix is not positive definite.
 *
 * Register use:
 *   rbx = k          r12 = n        r13 = A
 *   r14 = &A[k*n]    r15 = i        rcx = j        rdx = &A[i*n]
 *   xmm0 = sqrt'd diagonal (divisor), xmm1 = s, xmm2/xmm3 = scratch
 */
	.text
	.p2align	4
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		/* r12 = n */
	mov	%rsi, %r13		/* r13 = A */
	xor	%ebx, %ebx		/* k = 0 */

.Lk_loop:
	cmp	%r12, %rbx
	jge	.Lsuccess

	mov	%rbx, %rax
	imul	%r12, %rax
	lea	(%r13,%rax,8), %r14	/* r14 = &A[k*n] */

	/* sum = A[k*n+k] */
	movsd	(%r14,%rbx,8), %xmm0
	xor	%ecx, %ecx		/* j = 0 */
.Ldiag_loop:
	cmp	%rbx, %rcx
	jge	.Ldiag_done
	movsd	(%r14,%rcx,8), %xmm1	/* A[k*n+j] */
	mulsd	%xmm1, %xmm1		/* square it */
	subsd	%xmm1, %xmm0		/* sum -= A[k*n+j]^2 */
	inc	%rcx
	jmp	.Ldiag_loop
.Ldiag_done:
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0		/* sum <= 0.0 (or NaN) ? */
	jbe	.Lfail
	sqrtsd	%xmm0, %xmm0		/* sum = sqrt(sum) */
	movsd	%xmm0, (%r14,%rbx,8)	/* A[k*n+k] = L_kk */

	lea	1(%rbx), %r15		/* i = k+1 */
.Li_loop:
	cmp	%r12, %r15
	jge	.Lk_next

	mov	%r15, %rax
	imul	%r12, %rax
	lea	(%r13,%rax,8), %rdx	/* rdx = &A[i*n] */

	movsd	(%rdx,%rbx,8), %xmm1	/* s = A[i*n+k] */
	xor	%ecx, %ecx		/* j = 0 */
.Linner_loop:
	cmp	%rbx, %rcx
	jge	.Linner_done
	movsd	(%rdx,%rcx,8), %xmm2	/* A[i*n+j] */
	movsd	(%r14,%rcx,8), %xmm3	/* A[k*n+j] */
	mulsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm1		/* s -= A[i*n+j] * A[k*n+j] */
	inc	%rcx
	jmp	.Linner_loop
.Linner_done:
	divsd	%xmm0, %xmm1		/* s /= L_kk */
	movsd	%xmm1, (%rdx,%rbx,8)	/* A[i*n+k] = s */
	inc	%r15
	jmp	.Li_loop

.Lk_next:
	inc	%rbx
	jmp	.Lk_loop

.Lfail:
	lea	1(%rbx), %rax		/* return k+1 */
	jmp	.Lret
.Lsuccess:
	xor	%eax, %eax		/* return 0 */
.Lret:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	cholesky, .-cholesky

	.section	.note.GNU-stack,"",@progbits
