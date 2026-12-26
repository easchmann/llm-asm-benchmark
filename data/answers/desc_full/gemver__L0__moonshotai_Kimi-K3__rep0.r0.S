	.text
	.globl	gemver
	.type	gemver, @function

/* void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * SysV:  n=rdi, alpha=xmm0, beta=xmm1, A=rsi, u1=rdx, v1=rcx,
 *        u2=r8, v2=r9, w/x/y/z on stack.
 * After 5 pushes: w=48(%rsp), x=56(%rsp), y=64(%rsp), z=72(%rsp).
 */
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = n */
	movq	%rsi, %r13		/* r13 = A */
	movq	48(%rsp), %r15		/* r15 = w */
	movq	56(%rsp), %r14		/* r14 = x */
	vbroadcastsd %xmm0, %ymm14	/* ymm14 = alpha (all lanes) */
	vbroadcastsd %xmm1, %ymm15	/* ymm15 = beta  (all lanes) */

/* ------------------------------------------------------------------
 * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
	xorq	%rbx, %rbx		/* i = 0 */
.Lp1_i:
	cmpq	%r12, %rbx
	jge	.Lp1_done
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r10	/* r10 = &A[i*n] */
	vbroadcastsd (%rdx,%rbx,8), %ymm12	/* u1[i] */
	vbroadcastsd (%r8,%rbx,8), %ymm13	/* u2[i] */
	xorq	%r11, %r11		/* j = 0 */
.Lp1_16:
	leaq	16(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lp1_4
	vmovupd	(%r10,%r11,8), %ymm0	/* A chunks */
	vmovupd	32(%r10,%r11,8), %ymm1
	vmovupd	64(%r10,%r11,8), %ymm2
	vmovupd	96(%r10,%r11,8), %ymm3
	vmovupd	(%rcx,%r11,8), %ymm4	/* v1 chunks */
	vmovupd	32(%rcx,%r11,8), %ymm5
	vmovupd	64(%rcx,%r11,8), %ymm6
	vmovupd	96(%rcx,%r11,8), %ymm7
	vmovupd	(%r9,%r11,8), %ymm8	/* v2 chunks */
	vmovupd	32(%r9,%r11,8), %ymm9
	vmovupd	64(%r9,%r11,8), %ymm10
	vmovupd	96(%r9,%r11,8), %ymm11
	vfmadd231pd %ymm8, %ymm13, %ymm0	/* A += u2[i]*v2 */
	vfmadd231pd %ymm9, %ymm13, %ymm1
	vfmadd231pd %ymm10, %ymm13, %ymm2
	vfmadd231pd %ymm11, %ymm13, %ymm3
	vfmadd231pd %ymm4, %ymm12, %ymm0	/* A += u1[i]*v1 */
	vfmadd231pd %ymm5, %ymm12, %ymm1
	vfmadd231pd %ymm6, %ymm12, %ymm2
	vfmadd231pd %ymm7, %ymm12, %ymm3
	vmovupd	%ymm0, (%r10,%r11,8)
	vmovupd	%ymm1, 32(%r10,%r11,8)
	vmovupd	%ymm2, 64(%r10,%r11,8)
	vmovupd	%ymm3, 96(%r10,%r11,8)
	addq	$16, %r11
	jmp	.Lp1_16
.Lp1_4:
	leaq	4(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lp1_1
	vmovupd	(%r10,%r11,8), %ymm0
	vmovupd	(%rcx,%r11,8), %ymm4
	vmovupd	(%r9,%r11,8), %ymm8
	vfmadd231pd %ymm8, %ymm13, %ymm0
	vfmadd231pd %ymm4, %ymm12, %ymm0
	vmovupd	%ymm0, (%r10,%r11,8)
	addq	$4, %r11
	jmp	.Lp1_4
.Lp1_1:
	cmpq	%r12, %r11
	jge	.Lp1_next
	vmovsd	(%r10,%r11,8), %xmm0
	vmovsd	(%rcx,%r11,8), %xmm4
	vmovsd	(%r9,%r11,8), %xmm8
	vfmadd231sd %xmm8, %xmm13, %xmm0
	vfmadd231sd %xmm4, %xmm12, %xmm0
	vmovsd	%xmm0, (%r10,%r11,8)
	incq	%r11
	jmp	.Lp1_1
.Lp1_next:
	incq	%rbx
	jmp	.Lp1_i
.Lp1_done:

/* ------------------------------------------------------------------
 * Phase 2: x[i] += beta * A[j][i] * y[j]
 * Loop over rows j; accumulate into x vector with c_j = beta*y[j].
 * ------------------------------------------------------------------ */
	xorq	%rbx, %rbx		/* j = 0 */
.Lp2_j:
	cmpq	%r12, %rbx
	jge	.Lp2_done
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r10	/* r10 = &A[j*n] */
	movq	64(%rsp), %rax		/* y */
	vmovsd	(%rax,%rbx,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2	/* beta*y[j] */
	vbroadcastsd %xmm2, %ymm2
	xorq	%r11, %r11		/* i = 0 */
.Lp2_16:
	leaq	16(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lp2_4
	vmovupd	(%r14,%r11,8), %ymm0
	vmovupd	32(%r14,%r11,8), %ymm1
	vmovupd	64(%r14,%r11,8), %ymm3
	vmovupd	96(%r14,%r11,8), %ymm4
	vfmadd231pd (%r10,%r11,8), %ymm2, %ymm0	/* x += c_j*A[j][i] */
	vfmadd231pd 32(%r10,%r11,8), %ymm2, %ymm1
	vfmadd231pd 64(%r10,%r11,8), %ymm2, %ymm3
	vfmadd231pd 96(%r10,%r11,8), %ymm2, %ymm4
	vmovupd	%ymm0, (%r14,%r11,8)
	vmovupd	%ymm1, 32(%r14,%r11,8)
	vmovupd	%ymm3, 64(%r14,%r11,8)
	vmovupd	%ymm4, 96(%r14,%r11,8)
	addq	$16, %r11
	jmp	.Lp2_16
.Lp2_4:
	leaq	4(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lp2_1
	vmovupd	(%r14,%r11,8), %ymm0
	vfmadd231pd (%r10,%r11,8), %ymm2, %ymm0
	vmovupd	%ymm0, (%r14,%r11,8)
	addq	$4, %r11
	jmp	.Lp2_4
.Lp2_1:
	cmpq	%r12, %r11
	jge	.Lp2_next
	vmovsd	(%r14,%r11,8), %xmm0
	vfmadd231sd (%r10,%r11,8), %xmm2, %xmm0
	vmovsd	%xmm0, (%r14,%r11,8)
	incq	%r11
	jmp	.Lp2_1
.Lp2_next:
	incq	%rbx
	jmp	.Lp2_j
.Lp2_done:

/* ------------------------------------------------------------------
 * Phase 3: x[i] += z[i]
 * ------------------------------------------------------------------ */
	movq	72(%rsp), %r10		/* z */
	xorq	%r11, %r11
.Lp3_16:
	leaq	16(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lp3_4
	vmovupd	(%r14,%r11,8), %ymm0
	vmovupd	32(%r14,%r11,8), %ymm1
	vmovupd	64(%r14,%r11,8), %ymm2
	vmovupd	96(%r14,%r11,8), %ymm3
	vaddpd	(%r10,%r11,8), %ymm0, %ymm0
	vaddpd	32(%r10,%r11,8), %ymm1, %ymm1
	vaddpd	64(%r10,%r11,8), %ymm2, %ymm2
	vaddpd	96(%r10,%r11,8), %ymm3, %ymm3
	vmovupd	%ymm0, (%r14,%r11,8)
	vmovupd	%ymm1, 32(%r14,%r11,8)
	vmovupd	%ymm2, 64(%r14,%r11,8)
	vmovupd	%ymm3, 96(%r14,%r11,8)
	addq	$16, %r11
	jmp	.Lp3_16
.Lp3_4:
	leaq	4(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lp3_1
	vmovupd	(%r14,%r11,8), %ymm0
	vaddpd	(%r10,%r11,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%r11,8)
	addq	$4, %r11
	jmp	.Lp3_4
.Lp3_1:
	cmpq	%r12, %r11
	jge	.Lp3_done
	vmovsd	(%r14,%r11,8), %xmm0
	vaddsd	(%r10,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%r11,8)
	incq	%r11
	jmp	.Lp3_1
.Lp3_done:

/* ------------------------------------------------------------------
 * Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
 * Four independent vector accumulators per row.
 * ------------------------------------------------------------------ */
	xorq	%rbx, %rbx		/* i = 0 */
.Lp4_i:
	cmpq	%r12, %rbx
	jge	.Lp4_done
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r10	/* r10 = &A[i*n] */
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	xorq	%r11, %r11		/* j = 0 */
.Lp4_16:
	leaq	16(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lp4_4
	vmovupd	(%r10,%r11,8), %ymm0
	vmovupd	32(%r10,%r11,8), %ymm1
	vmovupd	64(%r10,%r11,8), %ymm2
	vmovupd	96(%r10,%r11,8), %ymm3
	vfmadd231pd (%r14,%r11,8), %ymm0, %ymm4	/* acc += A*x */
	vfmadd231pd 32(%r14,%r11,8), %ymm1, %ymm5
	vfmadd231pd 64(%r14,%r11,8), %ymm2, %ymm6
	vfmadd231pd 96(%r14,%r11,8), %ymm3, %ymm7
	addq	$16, %r11
	jmp	.Lp4_16
.Lp4_4:
	leaq	4(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lp4_reduce
	vmovupd	(%r10,%r11,8), %ymm0
	vfmadd231pd (%r14,%r11,8), %ymm0, %ymm4
	addq	$4, %r11
	jmp	.Lp4_4
.Lp4_reduce:
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	/* xmm4 = horizontal sum */
.Lp4_1:
	cmpq	%r12, %r11
	jge	.Lp4_store
	vmovsd	(%r10,%r11,8), %xmm6
	vfmadd231sd (%r14,%r11,8), %xmm6, %xmm4
	incq	%r11
	jmp	.Lp4_1
.Lp4_store:
	vmulsd	%xmm14, %xmm4, %xmm4	/* alpha * sum */
	vaddsd	(%r15,%rbx,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%rbx,8)
	incq	%rbx
	jmp	.Lp4_i
.Lp4_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
