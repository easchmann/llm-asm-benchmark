/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * x1[i] += sum_j A[i][j] * y_1[j]        (A * y_1)
 * x2[j] += sum_i A[i][j] * y_2[i]        (A^T * y_2)
 *
 * A is n x n, row-major.  System V AMD64:
 *   n=rdi, x1=rsi, x2=rdx, y_1=rcx, y_2=r8, A=r9
 */

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	mov	%rdi, %rax
	and	$-4, %rax		/* rax = n & ~3 : vectorized column limit */
	xor	%r10, %r10		/* r10 = i = 0 */

.Lrow:
	cmp	%rdi, %r10
	jae	.Lend

	vpxor	%ymm2, %ymm2, %ymm2		/* 4-lane accumulator for x1[i] */
	vbroadcastsd (%r8,%r10,8), %ymm3	/* y_2[i] replicated in all lanes */

	xor	%r11, %r11			/* r11 = j = 0 */
.Lvec:
	cmp	%rax, %r11
	jae	.Lvecdone

	vmovupd	(%r9,%r11,8), %ymm4		/* A[i][j .. j+3] */
	vmovupd	(%rcx,%r11,8), %ymm5		/* y_1[j .. j+3] */
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2		/* dot product lanes */

	vmulpd	%ymm3, %ymm4, %ymm5		/* A[i][j..j+3] * y_2[i] */
	vmovupd	(%rdx,%r11,8), %ymm1		/* x2[j .. j+3] */
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%r11,8)

	add	$4, %r11
	jmp	.Lvec

.Lvecdone:
	/* reduce the four accumulator lanes to one scalar in xmm2[0] */
	vextractf128	$1, %ymm2, %xmm5
	vaddpd	%xmm5, %xmm2, %xmm2		/* [a0+a2, a1+a3] */
	vhaddpd	%xmm2, %xmm2, %xmm2		/* [a0+a1+a2+a3, ...] */

.Lsc:
	cmp	%rdi, %r11
	jae	.Lrowend

	vmovsd	(%r9,%r11,8), %xmm4		/* A[i][j] */
	vmovsd	(%rcx,%r11,8), %xmm5		/* y_1[j] */
	vmulsd	%xmm5, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2		/* accumulate dot product */

	vmulsd	%xmm3, %xmm4, %xmm5		/* A[i][j] * y_2[i] (xmm3 low = y_2[i]) */
	vmovsd	(%rdx,%r11,8), %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%r11,8)

	inc	%r11
	jmp	.Lsc

.Lrowend:
	vmovsd	(%rsi,%r10,8), %xmm1		/* x1[i] */
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%r10,8)

	lea	(%r9,%rdi,8), %r9		/* advance row pointer by n doubles */
	inc	%r10
	jmp	.Lrow

.Lend:
	vzeroupper
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
