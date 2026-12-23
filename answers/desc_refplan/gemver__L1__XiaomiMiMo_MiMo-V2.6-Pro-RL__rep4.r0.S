/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64 ABI (GNU as, AT&T syntax):
 *   n = rdi, A = rsi, u1 = rdx, v1 = rcx, u2 = r8, v2 = r9
 *   alpha = xmm0, beta = xmm1
 *   on entry: w = 8(%rsp), x = 16(%rsp), y = 24(%rsp), z = 32(%rsp)
 *
 * A is row-major, element (i,j) is A[i*n + j].
 *
 *   1) A[i][j]  += u1[i]*v1[j] + u2[i]*v2[j]
 *   2) x        += beta * A' * y
 *   3) x        += z
 *   4) w        += alpha * A * x
 *
 * Register map inside the body:
 *   rdi  = n                   r15 = n & ~3 (full 4-wide blocks)
 *   rsi  = A base              r13 = pointer to current row of A
 *   r14  = row index           rax = column index
 *   r10  = w base              r11 = x base
 *   rbx  = y base              r12 = z base
 *   xmm0/xmm1 = alpha/beta
 */

	.text
	.p2align 4
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* stack arguments, 40 bytes higher after the 5 pushes */
	movq	48(%rsp), %r10		/* w */
	movq	56(%rsp), %r11		/* x */
	movq	64(%rsp), %rbx		/* y */
	movq	72(%rsp), %r12		/* z */

	movq	%rdi, %r15
	andq	$-4, %r15		/* r15 = n & ~3 */

	/* ---------------------------------------------------------------
	 * 1) A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
	 * --------------------------------------------------------------- */
	xorq	%r14, %r14		/* i = 0 */
	movq	%rsi, %r13		/* &A[i][0] */
.Lr1:
	vbroadcastsd	(%rdx,%r14,8), %ymm2	/* u1[i] */
	vbroadcastsd	(%r8,%r14,8), %ymm3	/* u2[i] */
	xorl	%eax, %eax
	cmpq	%r15, %rax
	jae	.Lt1
.Lv1:
	vmovupd	(%rcx,%rax,8), %ymm4		/* v1[j..] */
	vmulpd	%ymm4, %ymm2, %ymm5
	vmovupd	(%r9,%rax,8), %ymm4		/* v2[j..] */
	vmulpd	%ymm4, %ymm3, %ymm6
	vmovupd	(%r13,%rax,8), %ymm7
	vaddpd	%ymm5, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	%ymm7, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lv1
.Lt1:
	cmpq	%rdi, %rax
	jae	.Le1
.Ls1:
	vmovsd	(%rcx,%rax,8), %xmm4		/* v1[j] */
	vmulsd	%xmm4, %xmm2, %xmm5
	vmovsd	(%r9,%rax,8), %xmm4		/* v2[j] */
	vmulsd	%xmm4, %xmm3, %xmm6
	vmovsd	(%r13,%rax,8), %xmm7
	vaddsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7
	vmovsd	%xmm7, (%r13,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ls1
.Le1:
	leaq	(%r13,%rdi,8), %r13		/* next row */
	addq	$1, %r14
	cmpq	%rdi, %r14
	jb	.Lr1

	/* ---------------------------------------------------------------
	 * 2) x[c] += beta * sum_r A[r][c] * y[r]
	 *    (walk A row by row: x[c] += (beta*y[r]) * A[r][c])
	 * --------------------------------------------------------------- */
	xorq	%r14, %r14		/* r = 0 */
	movq	%rsi, %r13		/* &A[r][0] */
.Lr2:
	vmovsd	(%rbx,%r14,8), %xmm2	/* y[r] */
	vmulsd	%xmm1, %xmm2, %xmm2	/* beta*y[r] */
	vbroadcastsd	%xmm2, %ymm3
	xorl	%eax, %eax
	cmpq	%r15, %rax
	jae	.Lt2
.Lv2:
	vmovupd	(%r13,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm5
	vmovupd	(%r11,%rax,8), %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lv2
.Lt2:
	cmpq	%rdi, %rax
	jae	.Le2
.Ls2:
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm5
	vmovsd	(%r11,%rax,8), %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r11,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ls2
.Le2:
	leaq	(%r13,%rdi,8), %r13
	addq	$1, %r14
	cmpq	%rdi, %r14
	jb	.Lr2

	/* ---------------------------------------------------------------
	 * 3) x <- x + z
	 * --------------------------------------------------------------- */
	xorl	%eax, %eax
	cmpq	%r15, %rax
	jae	.Lt3
.Lv3:
	vmovupd	(%r12,%rax,8), %ymm2
	vmovupd	(%r11,%rax,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lv3
.Lt3:
	cmpq	%rdi, %rax
	jae	.Le3
.Ls3:
	vmovsd	(%r12,%rax,8), %xmm2
	vmovsd	(%r11,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r11,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ls3
.Le3:

	/* ---------------------------------------------------------------
	 * 4) w[i] <- w[i] + alpha * sum_j A[i][j] * x[j]
	 * --------------------------------------------------------------- */
	xorq	%r14, %r14		/* i = 0 */
	movq	%rsi, %r13		/* &A[i][0] */
.Lr4:
	vxorpd	%ymm2, %ymm2, %ymm2	/* vector accumulator */
	vxorpd	%xmm5, %xmm5, %xmm5	/* scalar accumulator */
	xorl	%eax, %eax
	cmpq	%r15, %rax
	jae	.Lt4
.Lv4:
	vmovupd	(%r13,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lv4
.Lt4:
	cmpq	%rdi, %rax
	jae	.Lred4
.Ls4:
	vmovsd	(%r13,%rax,8), %xmm3
	vmovsd	(%r11,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ls4
.Lred4:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	/* 2 partial sums */
	vhaddpd	%xmm2, %xmm2, %xmm2	/* total in lane 0 */
	vaddsd	%xmm5, %xmm2, %xmm2	/* plus scalar tail */
	vmulsd	%xmm0, %xmm2, %xmm2	/* alpha * dot */
	vmovsd	(%r10,%r14,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13
	addq	$1, %r14
	cmpq	%rdi, %r14
	jb	.Lr4

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
