/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B   (System V AMD64)
 *
 * A is m x m row-major, unit lower triangular: only A[k][i] with k > i
 * is read.  B is m x n row-major, updated in place:
 *   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 * Rows are processed in increasing i, so all rows k > i that are read
 * still hold their original values.
 *
 * Vectorized with AVX over the column index j: for each j-block the
 * accumulator starts at B[i][j], then every k contributes one broadcast
 * multiply-add of the scalar A[k][i] against B[k][j..].
 */

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	vbroadcastsd %xmm0, %ymm15	/* alpha in all 4 lanes */
	leaq	(,%rsi,8), %r13		/* r13 = 8*n  (B row stride) */
	leaq	(,%rdi,8), %r14		/* r14 = 8*m  (A row stride) */

	xorq	%r8, %r8		/* i = 0 */
	movq	%rcx, %r9		/* r9  = &B[i][0] */
	leaq	(%rdx,%r14), %r10	/* r10 = &A[(i+1)*m + i]  (first k) */
	leaq	-1(%rdi), %rdx		/* rdx = # of k terms = m-1-i */

.Lrow:
	movq	%r9, %r11		/* r11 = running pointer into row i */
	leaq	(%r9,%r13), %rcx	/* rcx = end of row i */

/* ---------- 16 doubles per j-step ---------- */
.Lblk16:
	leaq	128(%r11), %rax
	cmpq	%rcx, %rax
	ja	.Lblk4
	vmovupd	(%r11), %ymm0		/* acc = B[i][j..j+15] */
	vmovupd	32(%r11), %ymm1
	vmovupd	64(%r11), %ymm2
	vmovupd	96(%r11), %ymm3
	movq	%rdx, %rax		/* k counter */
	testq	%rax, %rax
	jz	.Lblk16_store
	leaq	(%r11,%r13), %rbx	/* rbx = &B[k][j], k = i+1 */
	movq	%r10, %r12		/* r12 = &A[k][i] */
.Lblk16_k:
	vbroadcastsd (%r12), %ymm4	/* A[k][i] in 4 lanes */
	vmulpd	(%rbx), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%rbx), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	64(%rbx), %ymm4, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmulpd	96(%rbx), %ymm4, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3
	addq	%r13, %rbx		/* k++ : next B row */
	addq	%r14, %r12		/* k++ : next A row */
	decq	%rax
	jnz	.Lblk16_k
.Lblk16_store:
	vmulpd	%ymm15, %ymm0, %ymm0	/* multiply by alpha */
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm0, (%r11)
	vmovupd	%ymm1, 32(%r11)
	vmovupd	%ymm2, 64(%r11)
	vmovupd	%ymm3, 96(%r11)
	addq	$128, %r11
	jmp	.Lblk16

/* ---------- 4 doubles per j-step ---------- */
.Lblk4:
	leaq	32(%r11), %rax
	cmpq	%rcx, %rax
	ja	.Lscalar
	vmovupd	(%r11), %ymm0		/* acc = B[i][j..j+3] */
	movq	%rdx, %rax
	testq	%rax, %rax
	jz	.Lblk4_store
	leaq	(%r11,%r13), %rbx
	movq	%r10, %r12
.Lblk4_k:
	vbroadcastsd (%r12), %ymm4
	vmulpd	(%rbx), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	%r13, %rbx
	addq	%r14, %r12
	decq	%rax
	jnz	.Lblk4_k
.Lblk4_store:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11)
	addq	$32, %r11
	jmp	.Lblk4

/* ---------- scalar tail (0..3 doubles) ---------- */
.Lscalar:
	cmpq	%rcx, %r11
	jae	.Lrowdone
	vmovsd	(%r11), %xmm0		/* acc = B[i][j] */
	movq	%rdx, %rax
	testq	%rax, %rax
	jz	.Lscalar_store
	leaq	(%r11,%r13), %rbx
	movq	%r10, %r12
.Lscalar_k:
	vmovsd	(%r12), %xmm4		/* A[k][i] */
	vmulsd	(%rbx), %xmm4, %xmm5	/* A[k][i] * B[k][j] */
	vaddsd	%xmm5, %xmm0, %xmm0
	addq	%r13, %rbx
	addq	%r14, %r12
	decq	%rax
	jnz	.Lscalar_k
.Lscalar_store:
	vmulsd	%xmm15, %xmm0, %xmm0	/* multiply by alpha */
	vmovsd	%xmm0, (%r11)
	addq	$8, %r11
	jmp	.Lscalar

.Lrowdone:
	addq	%r13, %r9		/* &B[i+1][0] */
	leaq	8(%r10,%r14), %r10	/* &A[(i+2)*m + (i+1)] : += 8*(m+1) */
	decq	%rdx			/* one fewer k term */
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lrow

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
