/* 2mm kernel:
 *   tmp = alpha * A*B      (ni x nj)
 *   D   = beta*D + tmp*C   (ni x nl)
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
 * r8=tmp r9=A  16(%rbp)=B  24(%rbp)=C  32(%rbp)=D
 *
 * Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512).
 */
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$56, %rsp

	/* stash scalars we will need later */
	vmovsd	%xmm0, -48(%rbp)	/* alpha */
	vmovsd	%xmm1, -56(%rbp)	/* beta  */
	movq	%rcx, -64(%rbp)		/* nl    */
	movq	%r8,  -72(%rbp)		/* tmp   */
	movq	%rdi, -80(%rbp)		/* ni    */

	movq	16(%rbp), %r10		/* B base */

	movq	%rsi, %r13
	shlq	$3, %r13		/* njs = nj*8 */

	vbroadcastsd	-48(%rbp), %ymm15	/* alpha broadcast */

	movq	%r8, %rax		/* tmp row pointer   */
	movq	%r9, %r12		/* A element pointer */

/* ---------------- phase 1: tmp = alpha * A * B ---------------- */
.L1_i:
	/* clear tmp row (nj doubles) */
	movq	%rsi, %rcx
	movq	%rax, %r15
	vxorpd	%ymm0, %ymm0, %ymm0
.L1_z4:
	cmpq	$4, %rcx
	jb	.L1_z1
	vmovupd	%ymm0, (%r15)
	addq	$32, %r15
	subq	$4, %rcx
	jmp	.L1_z4
.L1_z1:
	testq	%rcx, %rcx
	jz	.L1_zd
.L1_z1l:
	vmovsd	%xmm0, (%r15)
	addq	$8, %r15
	decq	%rcx
	jnz	.L1_z1l
.L1_zd:

	movq	%rdx, %r11		/* k counter = nk */
	movq	%r10, %r9		/* B pointer, walks row by row */
.L1_k:
	vbroadcastsd	(%r12), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1	/* alpha * A[i][k] */

	movq	%rsi, %rcx		/* j counter = nj */
	movq	%rax, %r15		/* tmp row walker */
.L1_j8:
	cmpq	$8, %rcx
	jb	.L1_j4
	vmovupd	(%r9), %ymm2
	vmovupd	32(%r9), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%r15), %ymm2, %ymm2
	vaddpd	32(%r15), %ymm3, %ymm3
	vmovupd	%ymm2, (%r15)
	vmovupd	%ymm3, 32(%r15)
	addq	$64, %r9
	addq	$64, %r15
	subq	$8, %rcx
	jmp	.L1_j8
.L1_j4:
	cmpq	$4, %rcx
	jb	.L1_j1
	vmovupd	(%r9), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r15), %ymm2, %ymm2
	vmovupd	%ymm2, (%r15)
	addq	$32, %r9
	addq	$32, %r15
	subq	$4, %rcx
.L1_j1:
	testq	%rcx, %rcx
	jz	.L1_jd
.L1_j1l:
	vmovsd	(%r9), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r15), %xmm2, %xmm2
	vmovsd	%xmm2, (%r15)
	addq	$8, %r9
	addq	$8, %r15
	decq	%rcx
	jnz	.L1_j1l
.L1_jd:
	/* r9 now points at the next row of B (advanced exactly nj*8) */
	addq	$8, %r12		/* next A element */
	decq	%r11
	jnz	.L1_k

	addq	%r13, %rax		/* next tmp row */
	decq	%rdi
	jnz	.L1_i

/* ---------------- phase 2: D = beta*D + tmp * C ---------------- */
	vbroadcastsd	-56(%rbp), %ymm15	/* beta broadcast */
	movq	-80(%rbp), %rdi		/* ni  */
	movq	-64(%rbp), %rcx		/* nl  */
	movq	-72(%rbp), %r8		/* tmp element pointer */
	movq	24(%rbp), %r10		/* C base */
	movq	32(%rbp), %rbx		/* D row pointer */
	movq	%rcx, %r15
	shlq	$3, %r15		/* nls = nl*8 */

.L2_i:
	/* D row *= beta */
	movq	%rcx, %r12
	movq	%rbx, %r14
.L2_s4:
	cmpq	$4, %r12
	jb	.L2_s1
	vmulpd	(%r14), %ymm15, %ymm2
	vmovupd	%ymm2, (%r14)
	addq	$32, %r14
	subq	$4, %r12
	jmp	.L2_s4
.L2_s1:
	testq	%r12, %r12
	jz	.L2_sd
.L2_s1l:
	vmulsd	(%r14), %xmm15, %xmm2
	vmovsd	%xmm2, (%r14)
	addq	$8, %r14
	decq	%r12
	jnz	.L2_s1l
.L2_sd:

	movq	%rsi, %r11		/* k counter = nj */
	movq	%r10, %r9		/* C pointer, walks row by row */
.L2_k:
	vbroadcastsd	(%r8), %ymm1	/* tmp[i][k] */
	movq	%rcx, %r12		/* j counter = nl */
	movq	%rbx, %r14		/* D row walker */
.L2_j8:
	cmpq	$8, %r12
	jb	.L2_j4
	vmovupd	(%r9), %ymm2
	vmovupd	32(%r9), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%r14), %ymm2, %ymm2
	vaddpd	32(%r14), %ymm3, %ymm3
	vmovupd	%ymm2, (%r14)
	vmovupd	%ymm3, 32(%r14)
	addq	$64, %r9
	addq	$64, %r14
	subq	$8, %r12
	jmp	.L2_j8
.L2_j4:
	cmpq	$4, %r12
	jb	.L2_j1
	vmovupd	(%r9), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r14), %ymm2, %ymm2
	vmovupd	%ymm2, (%r14)
	addq	$32, %r9
	addq	$32, %r14
	subq	$4, %r12
.L2_j1:
	testq	%r12, %r12
	jz	.L2_jd
.L2_j1l:
	vmovsd	(%r9), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r14), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14)
	addq	$8, %r9
	addq	$8, %r14
	decq	%r12
	jnz	.L2_j1l
.L2_jd:
	/* r9 now points at the next row of C (advanced exactly nl*8) */
	addq	$8, %r8			/* next tmp element */
	decq	%r11
	jnz	.L2_k

	addq	%r15, %rbx		/* next D row */
	decq	%rdi
	jnz	.L2_i

	vzeroupper
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
