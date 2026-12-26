	.text
	.globl	gemver
	.type	gemver, @function

/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V argument layout:
 *   rdi = n, xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   w, x, y, z passed on the stack (in that order)
 *
 * Computes, in order:
 *   1) A = A + u1*v1^T + u2*v2^T
 *   2) x = x + beta*A^T*y + z
 *   3) w = w + alpha*A*x
 */
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp		/* scratch + alignment */

	/* stack arguments (entry rsp offsets 8,16,24,32 + 72 bytes moved) */
	movq	80(%rsp), %r10		/* r10 = w */
	movq	88(%rsp), %r11		/* r11 = x */
	movq	96(%rsp), %r12		/* r12 = y */
	movq	104(%rsp), %r13		/* r13 = z */

	vmovsd	%xmm0, (%rsp)		/* save alpha for later broadcast */
	vmovsd	%xmm1, 8(%rsp)		/* save beta  for later broadcast */

	movq	%rdi, %r15
	shlq	$3, %r15		/* r15 = 8n = row stride in bytes */
	movq	%rdi, %rbp
	andq	$-4, %rbp		/* rbp = n & ~3 (vector bound) */

/* ------------------------------------------------------------------
 * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]   (row major, j vectorized)
 * ------------------------------------------------------------------ */
	movq	%rsi, %r14		/* r14 = &A[i][0] */
	xorl	%ebx, %ebx		/* i = 0 */
.Ls1_i:
	vbroadcastsd (%rdx,%rbx,8), %ymm4	/* u1[i] in all lanes */
	vbroadcastsd (%r8,%rbx,8),  %ymm5	/* u2[i] in all lanes */
	xorl	%eax, %eax		/* j = 0 */
	cmpq	%rbp, %rax		/* skip vector loop if n < 4 */
	jae	.Ls1_tail
	.p2align 4
.Ls1_vec:
	vmovupd	(%rcx,%rax,8), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6	/* t1 = u1[i]*v1[j] */
	vmovupd	(%r14,%rax,8), %ymm2
	vaddpd	%ymm6, %ymm2, %ymm2	/* A + t1 */
	vmovupd	(%r9,%rax,8), %ymm7
	vmulpd	%ymm5, %ymm7, %ymm7	/* t2 = u2[i]*v2[j] */
	vaddpd	%ymm7, %ymm2, %ymm2	/* (A + t1) + t2 */
	vmovupd	%ymm2, (%r14,%rax,8)
	addq	$4, %rax
	cmpq	%rbp, %rax
	jb	.Ls1_vec
.Ls1_tail:				/* remaining n&3 columns */
	cmpq	%rdi, %rax
	jae	.Ls1_next
	vmovsd	(%rcx,%rax,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vmovsd	(%r14,%rax,8), %xmm2
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	(%r9,%rax,8), %xmm7
	vmulsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)
	incq	%rax
	jmp	.Ls1_tail
.Ls1_next:
	addq	%r15, %r14		/* next row of A */
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Ls1_i

/* u1/v1/u2/v2 no longer needed: prepare n & ~15 for step 3 */
	movq	%rdi, %rcx
	andq	$-16, %rcx		/* rcx = n & ~15 */

/* ------------------------------------------------------------------
 * Step 2: x[j] += beta*A[i][j]*y[i] for every i, then x[j] += z[j]
 * Accumulate row by row directly into x (j vectorized).
 * ------------------------------------------------------------------ */
	vbroadcastsd 8(%rsp), %ymm9	/* beta in all lanes */
	movq	%rsi, %r14
	xorl	%ebx, %ebx		/* i = 0 */
.Ls2_i:
	vbroadcastsd (%r12,%rbx,8), %ymm4	/* y[i] in all lanes */
	xorl	%eax, %eax		/* j = 0 */
	cmpq	%rbp, %rax		/* skip vector loop if n < 4 */
	jae	.Ls2_tail
	.p2align 4
.Ls2_vec:
	vmovupd	(%r14,%rax,8), %ymm2
	vmulpd	%ymm9, %ymm2, %ymm2	/* beta*A[i][j] */
	vmulpd	%ymm4, %ymm2, %ymm2	/* *y[i] */
	vmovupd	(%r11,%rax,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3	/* x[j] + t */
	vmovupd	%ymm3, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%rbp, %rax
	jb	.Ls2_vec
.Ls2_tail:
	cmpq	%rdi, %rax
	jae	.Ls2_next
	vmovsd	(%r14,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	/* beta*A[i][j] */
	vmulsd	(%r12,%rbx,8), %xmm2, %xmm2	/* *y[i] */
	vmovsd	(%r11,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r11,%rax,8)
	incq	%rax
	jmp	.Ls2_tail
.Ls2_next:
	addq	%r15, %r14
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Ls2_i

	/* x[j] += z[j] */
	xorl	%eax, %eax
	cmpq	%rbp, %rax		/* skip vector loop if n < 4 */
	jae	.Ls2z_tail
	.p2align 4
.Ls2z_vec:
	vmovupd	(%r11,%rax,8), %ymm2
	vaddpd	(%r13,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%rbp, %rax
	jb	.Ls2z_vec
.Ls2z_tail:
	cmpq	%rdi, %rax
	jae	.Ls3_prep
	vmovsd	(%r11,%rax,8), %xmm2
	vaddsd	(%r13,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	jmp	.Ls2z_tail

/* ------------------------------------------------------------------
 * Step 3: w[i] += alpha * sum_j A[i][j]*x[j]   (vectorized dot product)
 * ------------------------------------------------------------------ */
.Ls3_prep:
	vbroadcastsd (%rsp), %ymm8	/* alpha in all lanes */
	movq	%rsi, %r14
	xorl	%ebx, %ebx		/* i = 0 */
.Ls3_i:
	vxorpd	%ymm2, %ymm2, %ymm2	/* four vector accumulators */
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	xorl	%eax, %eax		/* j = 0 */
	cmpq	%rcx, %rax
	jae	.Ls3_v4
	.p2align 4
.Ls3_v16:				/* 16 doubles per iteration */
	vmovupd	(%r14,%rax,8), %ymm6
	vmulpd	%ymm8, %ymm6, %ymm6	/* alpha*A[i][j] */
	vmulpd	(%r11,%rax,8), %ymm6, %ymm6	/* *x[j] */
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	32(%r14,%rax,8), %ymm7
	vmulpd	%ymm8, %ymm7, %ymm7
	vmulpd	32(%r11,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	vmovupd	64(%r14,%rax,8), %ymm6
	vmulpd	%ymm8, %ymm6, %ymm6
	vmulpd	64(%r11,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	96(%r14,%rax,8), %ymm7
	vmulpd	%ymm8, %ymm7, %ymm7
	vmulpd	96(%r11,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5
	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	.Ls3_v16
.Ls3_v4:				/* 4 doubles per iteration */
	cmpq	%rbp, %rax
	jae	.Ls3_scalar
.Ls3_v4loop:
	vmovupd	(%r14,%rax,8), %ymm6
	vmulpd	%ymm8, %ymm6, %ymm6
	vmulpd	(%r11,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%rbp, %rax
	jb	.Ls3_v4loop
.Ls3_scalar:
	vxorpd	%xmm6, %xmm6, %xmm6	/* scalar tail accumulator */
.Ls3_tail:
	cmpq	%rdi, %rax
	jae	.Ls3_hsum
	vmovsd	(%r14,%rax,8), %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7	/* alpha*A[i][j] */
	vmulsd	(%r11,%rax,8), %xmm7, %xmm7	/* *x[j] */
	vaddsd	%xmm7, %xmm6, %xmm6
	incq	%rax
	jmp	.Ls3_tail
.Ls3_hsum:
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2	/* xmm2 = sum of all 4 lanes */
	vaddsd	%xmm6, %xmm2, %xmm2	/* plus scalar tail */
	vaddsd	(%r10,%rbx,8), %xmm2, %xmm2	/* w[i] += ... */
	vmovsd	%xmm2, (%r10,%rbx,8)
	addq	%r15, %r14		/* next row of A */
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Ls3_i

	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
