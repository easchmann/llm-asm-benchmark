/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * B = alpha * A^T * B, A unit lower triangular (diagonal taken as 1,
 * only strictly lower entries read), row-major, in-place update of B.
 *
 * System V: m = rdi, n = rsi, alpha = xmm0, A = rdx, B = rcx.
 *
 * Result row i = alpha * (B[i] + sum_{k=i+1}^{m-1} A[k][i] * B[k]).
 * Rows are processed in increasing i; row i only reads rows k > i,
 * which have not been overwritten yet.
 */
	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	push	%rbx
	push	%r12

	mov	%rsi, %r12
	and	$-4, %r12		/* r12 = n & -4 (vector trip count) */

	vbroadcastsd	%xmm0, %ymm0	/* alpha broadcast to all 4 lanes */

	xor	%r9d, %r9d		/* i = 0 */
	mov	%rcx, %r8		/* r8 = &B[i][0] */

.Louter:
	/* set up the k = i+1 .. m-1 accumulation loop */
	lea	1(%r9), %r11		/* k = i + 1 */
	mov	%r11, %rax
	imul	%rdi, %rax		/* k*m */
	add	%r9, %rax		/* k*m + i */
	lea	(%rdx,%rax,8), %rax	/* rax = &A[k][i] */
	lea	(%r8,%rsi,8), %r10	/* r10 = &B[k][0] */

.Lkcheck:
	cmp	%rdi, %r11		/* k < m ? */
	jge	.Lscale

	vbroadcastsd	(%rax), %ymm2	/* ymm2 = A[k][i] (all lanes) */

	xor	%ebx, %ebx		/* j = 0 */
.Lkvec:
	cmp	%r12, %rbx		/* j < n&-4 ? */
	jge	.Lkscalar
	vmovupd	(%r8,%rbx,8), %ymm3	/* B[i][j..j+3] */
	vmovupd	(%r10,%rbx,8), %ymm4	/* B[k][j..j+3] */
	vmulpd	%ymm2, %ymm4, %ymm4	/* A[k][i] * B[k][j..j+3] */
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	add	$4, %rbx
	jmp	.Lkvec

.Lkscalar:
	cmp	%rsi, %rbx		/* j < n ? */
	jge	.Lknext
	vmovsd	(%r10,%rbx,8), %xmm4	/* B[k][j] */
	vmulsd	%xmm2, %xmm4, %xmm4	/* A[k][i] * B[k][j] */
	vaddsd	(%r8,%rbx,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rbx,8)
	add	$1, %rbx
	jmp	.Lkscalar

.Lknext:
	add	$1, %r11
	lea	(%r10,%rsi,8), %r10	/* next row of B */
	lea	(%rax,%rdi,8), %rax	/* &A[k+1][i] = &A[k][i] + 8*m */
	jmp	.Lkcheck

	/* row i now holds A^T B row i; scale it by alpha */
.Lscale:
	xor	%ebx, %ebx		/* j = 0 */
.Lsvec:
	cmp	%r12, %rbx
	jge	.Lsscalar
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	add	$4, %rbx
	jmp	.Lsvec

.Lsscalar:
	cmp	%rsi, %rbx
	jge	.Lnextrow
	vmulsd	(%r8,%rbx,8), %xmm0, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	add	$1, %rbx
	jmp	.Lsscalar

.Lnextrow:
	add	$1, %r9
	lea	(%r8,%rsi,8), %r8	/* next row of B */
	cmp	%rdi, %r9		/* i < m ? */
	jl	.Louter

	vzeroupper
	pop	%r12
	pop	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
