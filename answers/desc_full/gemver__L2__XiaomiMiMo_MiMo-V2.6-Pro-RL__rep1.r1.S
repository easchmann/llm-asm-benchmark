/*
 * gemver  --  x86-64 (System V ABI), GNU assembler, AT&T syntax
 *
 *   void gemver(long n, double alpha, double beta,
 *               double *A, const double *u1, const double *v1,
 *               const double *u2, const double *v2,
 *               double *w, double *x,
 *               const double *y, const double *z);
 *
 *   A = A + u1*v1' + u2*v2'
 *   x = x + beta*A'*y + z
 *   w = w + alpha*A*x
 *
 * Register usage on entry:
 *   rdi=n  xmm0=alpha  xmm1=beta  rsi=A  rdx=u1  rcx=v1  r8=u2  r9=v2
 *   stack: w(8) x(16) y(24) z(32)
 *
 * After the prologue (6 pushes + 24 bytes = 72 bytes):
 *   r12 = n, r13 = A, r14 = u1, rbx = v1, r15 = u2, rbp = v2, r11 = 8*n
 *   0(%rsp) = alpha, 8(%rsp) = beta
 *   80(%rsp) = w, 88(%rsp) = x, 96(%rsp) = y, 104(%rsp) = z
 */

	.text
	.p2align 4
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp		/* rsp 16-byte aligned */

	vmovsd	%xmm0, 0(%rsp)		/* alpha */
	vmovsd	%xmm1, 8(%rsp)		/* beta  */

	movq	%rdi, %r12		/* n   */
	movq	%rsi, %r13		/* A   */
	movq	%rdx, %r14		/* u1  */
	movq	%rcx, %rbx		/* v1  */
	movq	%r8,  %r15		/* u2  */
	movq	%r9,  %rbp		/* v2  */

	movq	%r12, %r11		/* row stride = 8*n */
	shlq	$3, %r11

	/*--------------------------------------------------------------
	 * Phase 1:  A = A + u1*v1' + u2*v2'
	 *-------------------------------------------------------------*/
	movq	%r12, %r10
	andq	$-4, %r10		/* r10 = n & ~3 (vector limit) */
	movq	%r13, %rax		/* rax = &A[i*n] */
	xorq	%rdi, %rdi		/* i = 0 */
.L1_i:
	vbroadcastsd	(%r14,%rdi,8), %ymm0	/* u1[i] */
	vbroadcastsd	(%r15,%rdi,8), %ymm1	/* u2[i] */
	xorq	%rdx, %rdx		/* j = 0 */
	testq	%r10, %r10
	jz	.L1_tail
.L1_vec:
	vmovupd	(%rax,%rdx,8), %ymm2
	vmovupd	(%rbx,%rdx,8), %ymm3
	vmovupd	(%rbp,%rdx,8), %ymm4
	vmulpd	%ymm0, %ymm3, %ymm3	/* u1[i]*v1[j..] */
	vmulpd	%ymm1, %ymm4, %ymm4	/* u2[i]*v2[j..] */
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax,%rdx,8)
	addq	$4, %rdx
	cmpq	%r10, %rdx
	jb	.L1_vec
.L1_tail:
	cmpq	%r12, %rdx
	jae	.L1_next
.L1_tloop:
	vmovsd	(%rax,%rdx,8), %xmm2
	vmovsd	(%rbx,%rdx,8), %xmm3
	vmovsd	(%rbp,%rdx,8), %xmm4
	vmulsd	%xmm0, %xmm3, %xmm3	/* xmm0 lane0 = u1[i] */
	vmulsd	%xmm1, %xmm4, %xmm4	/* xmm1 lane0 = u2[i] */
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax,%rdx,8)
	incq	%rdx
	cmpq	%r12, %rdx
	jb	.L1_tloop
.L1_next:
	addq	%r11, %rax
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.L1_i

	/*--------------------------------------------------------------
	 * Phase 2:  x = x + beta*A'*y + z
	 *-------------------------------------------------------------*/
	movq	88(%rsp), %r8		/* x */
	movq	104(%rsp), %r9		/* z */

	/* x = x + z */
	movq	%r12, %r10
	andq	$-4, %r10
	xorq	%rdx, %rdx
	testq	%r10, %r10
	jz	.L2z_tail
.L2z_vec:
	vmovupd	(%r8,%rdx,8), %ymm0
	vmovupd	(%r9,%rdx,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rdx,8)
	addq	$4, %rdx
	cmpq	%r10, %rdx
	jb	.L2z_vec
.L2z_tail:
	cmpq	%r12, %rdx
	jae	.L2_start
.L2z_tloop:
	vmovsd	(%r8,%rdx,8), %xmm0
	vmovsd	(%r9,%rdx,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rdx,8)
	incq	%rdx
	cmpq	%r12, %rdx
	jb	.L2z_tloop

.L2_start:
	movq	96(%rsp), %rcx		/* y */
	vmovsd	8(%rsp), %xmm7		/* beta */
	movq	%r13, %rax		/* &A[i*n] */
	xorq	%rdi, %rdi		/* i = 0 */
.L2_i:
	vmovsd	(%rcx,%rdi,8), %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0	/* s = beta*y[i] */
	vbroadcastsd	%xmm0, %ymm0
	xorq	%rdx, %rdx
	movq	%r12, %r10
	andq	$-4, %r10
	testq	%r10, %r10
	jz	.L2_tail
.L2_vec:
	vmovupd	(%r8,%rdx,8), %ymm1
	vmovupd	(%rax,%rdx,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rdx,8)
	addq	$4, %rdx
	cmpq	%r10, %rdx
	jb	.L2_vec
.L2_tail:
	cmpq	%r12, %rdx
	jae	.L2_next
.L2_tloop:
	vmovsd	(%r8,%rdx,8), %xmm1
	vmovsd	(%rax,%rdx,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rdx,8)
	incq	%rdx
	cmpq	%r12, %rdx
	jb	.L2_tloop
.L2_next:
	addq	%r11, %rax
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.L2_i

	/*--------------------------------------------------------------
	 * Phase 3:  w = w + alpha*A*x
	 *
	 * NOTE: scalar tail elements accumulate into %ymm5 (lane 0 only),
	 * never into %ymm0..%ymm3: a VEX 128-bit instruction would
	 * zero lanes 1..3 of the destination ymm register and would
	 * destroy the vector accumulators.
	 *-------------------------------------------------------------*/
	movq	88(%rsp), %r8		/* x */
	movq	80(%rsp), %r9		/* w */
	movq	%r13, %rax		/* &A[i*n] */
	xorq	%rdi, %rdi		/* i = 0 */
.L3_i:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm5, %ymm5, %ymm5	/* scalar tail accumulator */
	xorq	%rdx, %rdx		/* j = 0 */

	movq	%r12, %r10
	andq	$-16, %r10		/* 16 doubles per step */
	testq	%r10, %r10
	jz	.L3_vec4
.L3_vec16:
	vmovupd	(%rax,%rdx,8), %ymm4
	vmovupd	32(%rax,%rdx,8), %ymm6
	vmulpd	(%r8,%rdx,8), %ymm4, %ymm4
	vmulpd	32(%r8,%rdx,8), %ymm6, %ymm6
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
	vmovupd	64(%rax,%rdx,8), %ymm4
	vmovupd	96(%rax,%rdx,8), %ymm6
	vmulpd	64(%r8,%rdx,8), %ymm4, %ymm4
	vmulpd	96(%r8,%rdx,8), %ymm6, %ymm6
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$16, %rdx
	cmpq	%r10, %rdx
	jb	.L3_vec16

.L3_vec4:
	movq	%r12, %r10
	andq	$-4, %r10
	cmpq	%r10, %rdx
	jae	.L3_scal
.L3_vec4loop:
	vmovupd	(%rax,%rdx,8), %ymm4
	vmulpd	(%r8,%rdx,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rdx
	cmpq	%r10, %rdx
	jb	.L3_vec4loop

.L3_scal:
	cmpq	%r12, %rdx
	jae	.L3_reduce
.L3_scalloop:
	vmovsd	(%rax,%rdx,8), %xmm4
	vmulsd	(%r8,%rdx,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5	/* !!! keep ymm0..ymm3 intact */
	incq	%rdx
	cmpq	%r12, %rdx
	jb	.L3_scalloop

.L3_reduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* dot of vector part */
	vaddsd	%xmm5, %xmm0, %xmm0	/* + scalar-tail part */
	vmulsd	0(%rsp), %xmm0, %xmm0	/* alpha * dot */
	vmovsd	(%r9,%rdi,8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9,%rdi,8)

	addq	%r11, %rax
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.L3_i

	vzeroupper

	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
