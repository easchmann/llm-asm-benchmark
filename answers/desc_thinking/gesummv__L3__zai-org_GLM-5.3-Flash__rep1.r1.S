/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta, const double *A,
 *              const double *B, double *tmp, const double *x, double *y)
 *
 * System V AMD64 args: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rsi, B=%rdx,
 *                      tmp=%rcx, x=%r8, y=%r9
 *
 * Strategy:
 *   pass 1: tmp[i] = sum_j A[i][j] * x[j]
 *   pass 2: y[i]   = alpha * tmp[i] + beta * sum_j B[i][j] * x[j]
 *
 * Each row is reduced with AVX (4 doubles per iteration); the remainder
 * is handled with scalar double arithmetic. Only SSE2/AVX/AVX2 base
 * instructions are used (no FMA3, no AVX-512).
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save arguments in registers we can rely on. */
	movq	%rdi, %rbx		/* rbx = n */
	movq	%rsi, %r12		/* r12 = A (current row pointer) */
	movq	%rdx, %r15		/* r15 = B (kept for pass 2) */
	movq	%rcx, %r13		/* r13 = tmp */
	movq	%r8,  %r14		/* r14 = x */
	movq	%r9,  %rbp		/* rbp = y */

	vmovapd	%xmm0, %xmm10		/* xmm10 = alpha */
	vmovapd	%xmm1, %xmm11		/* xmm11 = beta  */

	/* ---------------- pass 1: tmp[i] = dot(A[i,:], x) ---------------- */
	xorl	%eax, %eax		/* rax = i */
.Lrow1:
	vxorpd	%ymm0, %ymm0, %ymm0	/* acc = 0 */
	xorl	%r10d, %r10d		/* r10 = j */
	movq	%rbx, %r11
	andq	$-4, %r11		/* r11 = n & ~3  (full vectors) */
.Lvec1:
	cmpq	%r11, %r10
	jae	.Ltail1
	vmovupd	(%r12,%r10,8), %ymm1	/* A[i][j..j+3] */
	vmovupd	(%r14,%r10,8), %ymm2	/* x[j..j+3]     */
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0	/* acc += A*x    */
	addq	$4, %r10
	jmp	.Lvec1
.Ltail1:
	cmpq	%rbx, %r10
	jae	.Lstore1
	vmovsd	(%r12,%r10,8), %xmm1	/* A[i][j] */
	vmulsd	(%r14,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Ltail1
.Lstore1:
	/* horizontal add of 4 partial sums */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	/* both lanes = total */
	vmovsd	%xmm0, (%r13)		/* tmp[i] = dot(A[i,:], x) */

	leaq	(%r12,%rbx,8), %r12	/* next row of A */
	addq	$8, %r13		/* next tmp element */
	incq	%rax
	cmpq	%rbx, %rax
	jb	.Lrow1

	/* ---------- pass 2: y[i] = alpha*tmp[i] + beta*dot(B[i,:], x) ---------- */
	movq	%r15, %r12		/* r12 = B (current row pointer) */
	/* rewind r13 from tmp + n*8 back to tmp */
	movq	%rbx, %r11
	shlq	$3, %r11
	subq	%r11, %r13		/* r13 = tmp base again */
	xorl	%eax, %eax		/* rax = i */
.Lrow2:
	vxorpd	%ymm0, %ymm0, %ymm0	/* acc = 0 */
	xorl	%r10d, %r10d		/* r10 = j */
	movq	%rbx, %r11
	andq	$-4, %r11		/* r11 = n & ~3 */
.Lvec2:
	cmpq	%r11, %r10
	jae	.Ltail2
	vmovupd	(%r12,%r10,8), %ymm1	/* B[i][j..j+3] */
	vmovupd	(%r14,%r10,8), %ymm2	/* x[j..j+3]    */
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Lvec2
.Ltail2:
	cmpq	%rbx, %r10
	jae	.Lstore2
	vmovsd	(%r12,%r10,8), %xmm1	/* B[i][j] */
	vmulsd	(%r14,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Ltail2
.Lstore2:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	/* both lanes = dot(B[i,:], x) */

	vmulsd	%xmm11, %xmm0, %xmm0	/* xmm0 = beta * dot(B[i,:], x) */
	vmovsd	(%r13), %xmm2		/* xmm2 = tmp[i] */
	vmulsd	%xmm2, %xmm10, %xmm2	/* xmm2 = alpha * tmp[i] */
	vaddsd	%xmm2, %xmm0, %xmm0	/* xmm0 = alpha*tmp[i] + beta*dot */
	vmovsd	%xmm0, (%rbp)		/* y[i] */

	leaq	(%r12,%rbx,8), %r12	/* next row of B */
	addq	$8, %r13		/* next tmp element */
	addq	$8, %rbp		/* next y element */
	incq	%rax
	cmpq	%rbx, %rax
	jb	.Lrow2

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gesummv, .-gesummv
