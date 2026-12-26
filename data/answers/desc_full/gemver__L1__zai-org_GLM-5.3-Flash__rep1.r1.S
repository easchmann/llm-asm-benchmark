/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64, GNU assembler (AT&T syntax).
 * Uses SSE2/AVX/AVX2 only (no AVX-512, no calls).
 */

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	/* Stack frame layout (rsp-relative after prologue):
	 *  16     : v1 base
	 *  24     : v2 base
	 *  32     : alpha
	 *  40     : beta
	 *  48     : A base
	 * 120,128,136,144 : w, x, y, z (incoming stack args) */

	movq	%rdi, %rbx              /* n */
	vmovsd	%xmm0, 32(%rsp)         /* save alpha */
	vmovsd	%xmm1, 40(%rsp)         /* save beta  */
	movq	%rsi, 48(%rsp)          /* A base */
	movq	%rcx, 16(%rsp)          /* v1 base */
	movq	%r9, 24(%rsp)           /* v2 base */

/* ------------------------------------------------------------------
 * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
	movq	%rdx, %r13              /* u1 */
	movq	%r8, %r14               /* u2 */
	movq	%rsi, %r12              /* A row pointer */
	movq	%rbx, %r11              /* row counter */

.Lp1row:
	vmovsd	(%r13), %xmm4           /* u1[i] */
	vbroadcastsd %xmm4, %ymm2
	vmovsd	(%r14), %xmm5           /* u2[i] */
	vbroadcastsd %xmm5, %ymm3

	movq	16(%rsp), %r15          /* v1 inner pointer */
	movq	24(%rsp), %rbp          /* v2 inner pointer */
	movq	%r12, %r10              /* A inner pointer */
	movq	%rbx, %rax
	shrq	$2, %rax
	je	.Lp1tail
.Lp1vec:
	vmovupd	(%r15), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0     /* u1[i]*v1[j..] */
	vmovupd	(%rbp), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1     /* u2[i]*v2[j..] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r10), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	addq	$32, %r15
	addq	$32, %rbp
	addq	$32, %r10
	decq	%rax
	jne	.Lp1vec
.Lp1tail:
	movq	%rbx, %rax
	andq	$3, %rax
	je	.Lp1next
.Lp1scal:
	vmovsd	(%r15), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rbp), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r10), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)
	addq	$8, %r15
	addq	$8, %rbp
	addq	$8, %r10
	decq	%rax
	jne	.Lp1scal
.Lp1next:
	leaq	(%r12,%rbx,8), %r12     /* next A row */
	addq	$8, %r13
	addq	$8, %r14
	decq	%r11
	jne	.Lp1row

/* ------------------------------------------------------------------
 * Phase 2:  x[i] += beta * sum_j A[j][i]*y[j]
 * Vectorized across columns i in tiles of 32, then 4, then scalar.
 * r11 = current A column base, r10 = walking pointer reset per tile.
 * ------------------------------------------------------------------ */
	movq	128(%rsp), %r12         /* x */
	movq	136(%rsp), %rcx         /* y base */
	movq	48(%rsp), %r11          /* A column base */

	movq	%rbx, %rsi
	shrq	$5, %rsi                /* number of 32-wide tiles */
	je	.Lp2t4
.Lp2t32:
	vmovupd	   (%r12), %ymm0
	vmovupd	  32(%r12), %ymm1
	vmovupd	  64(%r12), %ymm2
	vmovupd	  96(%r12), %ymm3
	vmovupd	 128(%r12), %ymm4
	vmovupd	 160(%r12), %ymm5
	vmovupd	 192(%r12), %ymm6
	vmovupd	 224(%r12), %ymm7
	movq	%rcx, %r13              /* y pointer */
	movq	%r11, %r10              /* reset walk pointer to column base */
	movq	%rbx, %rdi              /* j counter */
.Lp2j32:
	vmovsd	(%r13), %xmm8
	vmulsd	40(%rsp), %xmm8, %xmm8  /* beta*y[j] */
	vbroadcastsd %xmm8, %ymm9
	vmulpd	   (%r10), %ymm9, %ymm10
	vaddpd	%ymm10, %ymm0, %ymm0
	vmulpd	  32(%r10), %ymm9, %ymm10
	vaddpd	%ymm10, %ymm1, %ymm1
	vmulpd	  64(%r10), %ymm9, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmulpd	  96(%r10), %ymm9, %ymm10
	vaddpd	%ymm10, %ymm3, %ymm3
	vmulpd	 128(%r10), %ymm9, %ymm10
	vaddpd	%ymm10, %ymm4, %ymm4
	vmulpd	 160(%r10), %ymm9, %ymm10
	vaddpd	%ymm10, %ymm5, %ymm5
	vmulpd	 192(%r10), %ymm9, %ymm10
	vaddpd	%ymm10, %ymm6, %ymm6
	vmulpd	 224(%r10), %ymm9, %ymm10
	vaddpd	%ymm10, %ymm7, %ymm7
	leaq	(%r10,%rbx,8), %r10     /* next A row */
	addq	$8, %r13
	decq	%rdi
	jne	.Lp2j32
	vmovupd	%ymm0,    (%r12)
	vmovupd	%ymm1,  32(%r12)
	vmovupd	%ymm2,  64(%r12)
	vmovupd	%ymm3,  96(%r12)
	vmovupd	%ymm4, 128(%r12)
	vmovupd	%ymm5, 160(%r12)
	vmovupd	%ymm6, 192(%r12)
	vmovupd	%ymm7, 224(%r12)
	addq	$256, %r11              /* next tile's A column base */
	addq	$256, %r12
	decq	%rsi
	jne	.Lp2t32

.Lp2t4:
	movq	%rbx, %rsi
	andq	$31, %rsi
	shrq	$2, %rsi                /* number of 4-wide tiles */
	je	.Lp2fl
.Lp2t4loop:
	vmovupd	(%r12), %ymm0
	movq	%r11, %r10              /* reset walk pointer */
	movq	%rcx, %r13
	movq	%rbx, %rdi
.Lp2j4:
	vmovsd	(%r13), %xmm8
	vmulsd	40(%rsp), %xmm8, %xmm8
	vbroadcastsd %xmm8, %ymm9
	vmulpd	(%r10), %ymm9, %ymm10
	vaddpd	%ymm10, %ymm0, %ymm0
	leaq	(%r10,%rbx,8), %r10
	addq	$8, %r13
	decq	%rdi
	jne	.Lp2j4
	vmovupd	%ymm0, (%r12)
	addq	$32, %r11
	addq	$32, %r12
	decq	%rsi
	jne	.Lp2t4loop

.Lp2fl:
	movq	%rbx, %rsi
	andq	$3, %rsi                /* remaining columns */
	je	.Lp3
.Lp2col:
	movq	%r11, %rdx              /* walks A column */
	movq	%rcx, %r13              /* y */
	movq	%rbx, %rdi              /* j counter */
	vxorpd	%xmm8, %xmm8, %xmm8
.Lp2sj:
	vmovsd	(%rdx), %xmm9           /* A[j][i] */
	vmovsd	(%r13), %xmm10          /* y[j] */
	vmulsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	leaq	(%rdx,%rbx,8), %rdx
	addq	$8, %r13
	decq	%rdi
	jne	.Lp2sj
	vmulsd	40(%rsp), %xmm8, %xmm8  /* * beta */
	vaddsd	(%r12), %xmm8, %xmm8    /* += x[i] */
	vmovsd	%xmm8, (%r12)
	addq	$8, %r12
	addq	$8, %r11
	decq	%rsi
	jne	.Lp2col

/* ------------------------------------------------------------------
 * Phase 3:  x[i] += z[i]
 * ------------------------------------------------------------------ */
.Lp3:
	movq	128(%rsp), %r12         /* x */
	movq	144(%rsp), %r11         /* z */
	movq	%rbx, %rax
	cmpq	$4, %rax
	jb	.Lp3tail
.Lp3vec:
	vmovupd	(%r12), %ymm0
	vaddpd	(%r11), %ymm0, %ymm0
	vmovupd	%ymm0, (%r12)
	addq	$32, %r12
	addq	$32, %r11
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lp3vec
.Lp3tail:
	testq	%rax, %rax
	je	.Lp4
.Lp3s:
	vmovsd	(%r12), %xmm2
	vaddsd	(%r11), %xmm2, %xmm2
	vmovsd	%xmm2, (%r12)
	addq	$8, %r12
	addq	$8, %r11
	decq	%rax
	jne	.Lp3s

/* ------------------------------------------------------------------
 * Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]
 * ------------------------------------------------------------------ */
.Lp4:
	movq	120(%rsp), %r14         /* w */
	movq	128(%rsp), %rcx         /* x base */
	movq	48(%rsp), %r12          /* A base (row pointer) */
	movq	%rbx, %rsi              /* row counter */
.Lp4row:
	vxorpd	%ymm15, %ymm15, %ymm15  /* dot accumulator */
	movq	%r12, %r10
	movq	%rcx, %r13
	movq	%rbx, %rdi
	shrq	$2, %rdi
	je	.Lp4tail
.Lp4vec:
	vmovupd	(%r13), %ymm0           /* x[j..] */
	vmulpd	(%r10), %ymm0, %ymm1    /* A[i][j..]*x[j..] */
	vaddpd	%ymm1, %ymm15, %ymm15
	addq	$32, %r10
	addq	$32, %r13
	decq	%rdi
	jne	.Lp4vec
.Lp4tail:
	movq	%rbx, %rax
	andq	$3, %rax
	vxorpd	%xmm5, %xmm5, %xmm5     /* scalar leftover accumulator */
	je	.Lp4h
.Lp4s:
	vmovsd	(%r10), %xmm3           /* A[i][j] */
	vmovsd	(%r13), %xmm4           /* x[j] */
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	addq	$8, %r10
	addq	$8, %r13
	decq	%rax
	jne	.Lp4s
.Lp4h:
	vextractf128 $1, %ymm15, %xmm2
	vaddpd	%xmm15, %xmm2, %xmm2    /* [a0+a2, a1+a3] */
	vhaddpd	%xmm2, %xmm2, %xmm2     /* total in low lane */
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	32(%rsp), %xmm2, %xmm2  /* * alpha */
	vaddsd	(%r14), %xmm2, %xmm2    /* += w[i] */
	vmovsd	%xmm2, (%r14)
	leaq	(%r12,%rbx,8), %r12
	addq	$8, %r14
	decq	%rsi
	jne	.Lp4row

	vzeroupper
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
