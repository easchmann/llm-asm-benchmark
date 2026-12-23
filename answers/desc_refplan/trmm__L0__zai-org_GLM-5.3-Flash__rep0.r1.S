/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * B[i][j] = alpha * ( B[i][j] + sum_{k>i} A[k][i] * B[k][j] )
 * A unit lower triangular (only k > i entries read), row-major.
 */
	.text
	.globl trmm
trmm:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rsi, %r15		/* r15 = n */
	mov	%rsi, %r12
	and	$-4, %r12		/* r12 = n & -4 (vector part length) */
	mov	%rsi, %r13
	shl	$3, %r13		/* r13 = 8*n (B row stride) */
	mov	%rdi, %r14
	shl	$3, %r14		/* r14 = 8*m (A advance per k) */
	vbroadcastsd %xmm0, %ymm0	/* ymm0 = alpha broadcast */
	mov	%rcx, %r8		/* r8 = row i of B */
	xor	%r9, %r9		/* r9 = i */

.Liloop:
	/* point at k = i+1 */
	lea	1(%r9), %r11		/* r11 = k = i+1 */
	lea	(%r8,%r13), %r10	/* r10 = B row k */
	lea	1(%r9), %rax
	imul	%rdi, %rax
	add	%r9, %rax
	shl	$3, %rax
	add	%rdx, %rax		/* rax = &A[k][i] */

	cmp	%rdi, %r11
	jge	.Lnoscalek

.Lkloop:
	vbroadcastsd	(%rax), %ymm2	/* ymm2 = A[k][i] */

	xor	%rbx, %rbx		/* j = 0 */
	cmp	%r12, %rbx
	jae	.Lktail			/* skip vector part if r12 == 0 */
.Lvloop:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	(%r10,%rbx,8), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	add	$4, %rbx
	cmp	%r12, %rbx
	jb	.Lvloop

.Lktail:
	cmp	%r15, %rbx
	jge	.Lknext
.Lsloop:
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	(%r10,%rbx,8), %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	inc	%rbx
	cmp	%r15, %rbx
	jb	.Lsloop

.Lknext:
	inc	%r11
	add	%r13, %r10		/* next row of B */
	add	%r14, %rax		/* next &A[k][i] (8*m per k) */
	cmp	%rdi, %r11
	jb	.Lkloop

.Lnoscalek:
	/* scale row i by alpha */
	xor	%rbx, %rbx
	cmp	%r12, %rbx
	jae	.Lstail			/* skip vector part if r12 == 0 */
.Lsvloop:
	vmulpd	(%r8,%rbx,8), %ymm0, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	add	$4, %rbx
	cmp	%r12, %rbx
	jb	.Lsvloop

.Lstail:
	cmp	%r15, %rbx
	jge	.Lrownext
.Lssloop:
	vmulsd	(%r8,%rbx,8), %xmm0, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	inc	%rbx
	cmp	%r15, %rbx
	jb	.Lssloop

.Lrownext:
	add	%r13, %r8		/* next row of B */
	inc	%r9
	cmp	%rdi, %r9
	jb	.Liloop

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
