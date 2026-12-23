/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 * C : n x n,  A : n x m, both row-major (element (i,j) of a matrix with c
 * columns is at index i*c + j).
 *
 * Only the lower triangle of C (j <= i, diagonal included) is updated:
 *
 *     for (i = 0; i < n; i++)
 *         for (j = 0; j <= i; j++)
 *             C[i,j] = beta * C[i,j] + alpha * sum_{k=0}^{m-1} A[i,k]*A[j,k];
 *
 * The implementation groups the work as
 *
 *     for (j-block)
 *         for (i = jblock_first .. n-1)
 *             for (j in block, j <= i)
 *                 C[i,j] = beta*C[i,j] + alpha * dot(row_i, row_j)
 *
 * which keeps a whole run of consecutive rows of A in cache (rows j of the
 * block are reused for every i inside the block) and lets the dot product run
 * over contiguous memory with AVX1/AVX2 vector loads (4 doubles).
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp		/* 0:Jmax  8:J  16:cnt  24:jb */

	vmovapd	%xmm0, %xmm14		/* alpha */
	vmovapd	%xmm1, %xmm15		/* beta  */

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r14		/* m */
	movq	%rdx, %rbp		/* C */
	movq	%rcx, %r15		/* A */

	testq	%r12, %r12
	jle	.Lsyrk_ret
	testq	%r14, %r14
	jle	.Lsyrk_ret

	movq	%r12, %r13
	shlq	$3, %r13		/* sc = n * 8 */
	movq	%r14, %rbx
	shlq	$3, %rbx		/* sm = m * 8 */

	/* Jmax = clamp(32768 / m, 1, 256): rows of A that we keep around */
	movl	$32768, %eax
	xorl	%edx, %edx
	divq	%r14
	cmpq	$256, %rax
	jbe	.Lsyrk_jmax1
	movq	$256, %rax
.Lsyrk_jmax1:
	testq	%rax, %rax
	jnz	.Lsyrk_jmax2
	movq	$1, %rax
.Lsyrk_jmax2:
	movq	%rax, 0(%rsp)		/* Jmax */
	movq	$0, 24(%rsp)		/* jb = 0 */

.Lsyrk_block:
	movq	24(%rsp), %r10		/* jb */
	movq	%r12, %rax
	subq	%r10, %rax		/* rax = n - jb (== # of i rows left) */
	jle	.Lsyrk_ret

	/* J = min(Jmax, n - jb) */
	movq	0(%rsp), %rdi		/* Jmax */
	movq	%rdi, %rcx
	cmpq	%rax, %rdi
	jbe	.Lsyrk_jsel
	movq	%rax, %rcx		/* J = n - jb */
.Lsyrk_jsel:
	movq	%rcx, 8(%rsp)		/* J */

	/* r9 = &C[jb*n + jb] */
	movq	%r10, %rdi
	imulq	%r13, %rdi		/* jb * sc */
	leaq	(%rbp,%rdi), %r9
	leaq	(%r9,%r10,8), %r9	/* + jb * 8 */

	/* r10 = &A[jb*m]  (first row of this j-block) */
	movq	%r10, %rdi
	imulq	%rbx, %rdi		/* jb * sm */
	leaq	(%r15,%rdi), %r10

	movq	%r10, %r8		/* pointer to row i of A, starts at row jb */
	movq	$1, 16(%rsp)		/* cnt = i - jb + 1 (clamped below) */

.Lsyrk_iloop:
	movq	16(%rsp), %r11		/* number of j in this block with j <= i */
	movq	8(%rsp), %rdi		/* J */
	cmpq	%rdi, %r11
	jbe	.Lsyrk_cntok
	movq	%rdi, %r11		/* cnt = J */
.Lsyrk_cntok:
	movq	%r9, %rdx		/* &C[i*n + jb] */
	movq	%r10, %rsi		/* &A[jb*m] (row j) */

.Lsyrk_jloop:				/* rdi: row i, rsi: row j  (j <= i) */
	movq	%r8, %rdi		/* reset row i cursor */
	movq	%r14, %rcx		/* m */

	/* ---- dot = sum_k row_i[k] * row_j[k];  result in xmm2 ---- */
	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1
	cmpq	$8, %rcx
	jb	.Lsyrk_k4
.Lsyrk_k8:
	vmovupd	(%rdi), %ymm2
	vmovupd	(%rsi), %ymm3
	vmovupd	32(%rdi), %ymm4
	vmovupd	32(%rsi), %ymm5
	vmulpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm1, %ymm1
	addq	$64, %rdi
	addq	$64, %rsi
	subq	$8, %rcx
	cmpq	$8, %rcx
	jae	.Lsyrk_k8
.Lsyrk_k4:
	cmpq	$4, %rcx
	jb	.Lsyrk_kreduce
	vmovupd	(%rdi), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rcx
.Lsyrk_kreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
.Lsyrk_k1:				/* 0..3 remaining elements */
	testq	%rcx, %rcx
	jz	.Lsyrk_kdone
.Lsyrk_k1loop:
	vmovsd	(%rdi), %xmm3
	vmulsd	(%rsi), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lsyrk_k1loop
.Lsyrk_kdone:
	/* xmm2 = dot, rdi/rsi advanced past row i / to the row after row j */

	/* C[i,j] = beta * C[i,j] + alpha * dot */
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1	/* beta * C[i,j] */
	vmulsd	%xmm14, %xmm2, %xmm2	/* alpha * dot */
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)

	addq	$8, %rdx		/* next column of C */
	decq	%r11
	jnz	.Lsyrk_jloop

	addq	%r13, %r9		/* next row of C: C[(i+1)*n + jb] */
	addq	%rbx, %r8		/* next row i of A */
	incq	16(%rsp)		/* cnt++ (clamped above) */
	decq	%rax
	jnz	.Lsyrk_iloop

	/* next j-block */
	movq	24(%rsp), %rcx
	addq	8(%rsp), %rcx		/* jb += J */
	movq	%rcx, 24(%rsp)
	jmp	.Lsyrk_block

.Lsyrk_ret:
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
