/* call-id: 797069 */
/*
 * void cross_accumulate(const double *b, double *v, long n,
 *                       const double *K, double *u, const double *c)
 *
 *   u = u + K*b        (K column-major: K(i,j) = K[j*n+i])
 *   v = v + K^T*c
 *
 * One pass over K: for each column j,
 *      u   += b[j] * K(:,j)        (axpy)
 *      v[j] += dot(K(:,j), c)      (dot)
 * Four columns are handled per outer iteration so that u and c are
 * loaded only once per four columns.
 *
 * SSE2/AVX only (no FMA, no AVX-512).
 */

	.text
	.globl	cross_accumulate
	.type	cross_accumulate, @function
cross_accumulate:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* rdi=b  rsi=v  rdx=n  rcx=K  r8=u  r9=c */
	testq	%rdx, %rdx
	jle	.Lret

	movq	%rdx, %r10
	shlq	$3, %r10		/* r10 = n*8  : column stride / i-loop end */
	movq	%rdx, %rbx
	andq	$-4, %rbx
	shlq	$3, %rbx		/* rbx = (n & ~3)*8 : vectorized part of i */

	xorq	%rax, %rax		/* j = 0 */

	movq	%rdx, %r14
	subq	$3, %r14		/* r14 = n-3 ; run 4-col loop while j < n-3 */
	jle	.Lcol1

	leaq	(%rcx,%r10), %r12	/* column j+1 */
	leaq	(%r12,%r10), %r15	/* column j+2 */
	leaq	(%r15,%r10), %rbp	/* column j+3 */

/* ---------------- four columns at a time ---------------- */
.Lcol4:
	vbroadcastsd	(%rdi,%rax,8), %ymm8
	vbroadcastsd	8(%rdi,%rax,8), %ymm9
	vbroadcastsd	16(%rdi,%rax,8), %ymm10
	vbroadcastsd	24(%rdi,%rax,8), %ymm11
	vxorpd	%ymm12, %ymm12, %ymm12
	vxorpd	%ymm13, %ymm13, %ymm13
	vxorpd	%ymm14, %ymm14, %ymm14
	vxorpd	%ymm15, %ymm15, %ymm15

	xorq	%r11, %r11
	cmpq	%rbx, %r11
	jae	.Lcol4_red
.Lcol4_v:
	vmovupd	(%r8,%r11), %ymm0	/* u[i..i+3] */
	vmovupd	(%r9,%r11), %ymm1	/* c[i..i+3] */
	vmovupd	(%rcx,%r11), %ymm2
	vmovupd	(%r12,%r11), %ymm3
	vmovupd	(%r15,%r11), %ymm4
	vmovupd	(%rbp,%r11), %ymm5

	vmulpd	%ymm8, %ymm2, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm2, %ymm7
	vaddpd	%ymm7, %ymm12, %ymm12

	vmulpd	%ymm9, %ymm3, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm3, %ymm7
	vaddpd	%ymm7, %ymm13, %ymm13

	vmulpd	%ymm10, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm4, %ymm7
	vaddpd	%ymm7, %ymm14, %ymm14

	vmulpd	%ymm11, %ymm5, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm5, %ymm7
	vaddpd	%ymm7, %ymm15, %ymm15

	vmovupd	%ymm0, (%r8,%r11)

	addq	$32, %r11
	cmpq	%rbx, %r11
	jb	.Lcol4_v

.Lcol4_red:
	/* horizontal reduction of the four dot accumulators */
	vextractf128	$1, %ymm12, %xmm6
	vaddpd	%xmm6, %xmm12, %xmm12
	vunpckhpd	%xmm12, %xmm12, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12

	vextractf128	$1, %ymm13, %xmm6
	vaddpd	%xmm6, %xmm13, %xmm13
	vunpckhpd	%xmm13, %xmm13, %xmm6
	vaddsd	%xmm6, %xmm13, %xmm13

	vextractf128	$1, %ymm14, %xmm6
	vaddpd	%xmm6, %xmm14, %xmm14
	vunpckhpd	%xmm14, %xmm14, %xmm6
	vaddsd	%xmm6, %xmm14, %xmm14

	vextractf128	$1, %ymm15, %xmm6
	vaddpd	%xmm6, %xmm15, %xmm15
	vunpckhpd	%xmm15, %xmm15, %xmm6
	vaddsd	%xmm6, %xmm15, %xmm15

	/* scalar remainder of the i loop */
	cmpq	%r10, %r11
	jae	.Lcol4_store
.Lcol4_s:
	vmovsd	(%r8,%r11), %xmm0
	vmovsd	(%r9,%r11), %xmm1
	vmovsd	(%rcx,%r11), %xmm2
	vmovsd	(%r12,%r11), %xmm3
	vmovsd	(%r15,%r11), %xmm4
	vmovsd	(%rbp,%r11), %xmm5

	vmulsd	%xmm8, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm2, %xmm7
	vaddsd	%xmm7, %xmm12, %xmm12

	vmulsd	%xmm9, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm3, %xmm7
	vaddsd	%xmm7, %xmm13, %xmm13

	vmulsd	%xmm10, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm4, %xmm7
	vaddsd	%xmm7, %xmm14, %xmm14

	vmulsd	%xmm11, %xmm5, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm5, %xmm7
	vaddsd	%xmm7, %xmm15, %xmm15

	vmovsd	%xmm0, (%r8,%r11)

	addq	$8, %r11
	cmpq	%r10, %r11
	jb	.Lcol4_s

.Lcol4_store:
	vmovsd	(%rsi,%rax,8), %xmm0
	vaddsd	%xmm12, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)
	vmovsd	8(%rsi,%rax,8), %xmm0
	vaddsd	%xmm13, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rsi,%rax,8)
	vmovsd	16(%rsi,%rax,8), %xmm0
	vaddsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, 16(%rsi,%rax,8)
	vmovsd	24(%rsi,%rax,8), %xmm0
	vaddsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 24(%rsi,%rax,8)

	leaq	(%r10,%r10), %r13
	addq	%r13, %r13		/* r13 = 4*n*8 */
	addq	%r13, %rcx
	addq	%r13, %r12
	addq	%r13, %r15
	addq	%r13, %rbp
	addq	$4, %rax
	cmpq	%r14, %rax
	jl	.Lcol4

/* ---------------- leftover columns, one at a time ---------------- */
.Lcol1:
	cmpq	%rdx, %rax
	jge	.Lret
.Lcol1_loop:
	vbroadcastsd	(%rdi,%rax,8), %ymm8
	vxorpd	%ymm12, %ymm12, %ymm12

	xorq	%r11, %r11
	cmpq	%rbx, %r11
	jae	.Lcol1_red
.Lcol1_v:
	vmovupd	(%r8,%r11), %ymm0
	vmovupd	(%r9,%r11), %ymm1
	vmovupd	(%rcx,%r11), %ymm2
	vmulpd	%ymm8, %ymm2, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm2, %ymm7
	vaddpd	%ymm7, %ymm12, %ymm12
	vmovupd	%ymm0, (%r8,%r11)
	addq	$32, %r11
	cmpq	%rbx, %r11
	jb	.Lcol1_v

.Lcol1_red:
	vextractf128	$1, %ymm12, %xmm6
	vaddpd	%xmm6, %xmm12, %xmm12
	vunpckhpd	%xmm12, %xmm12, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12

	cmpq	%r10, %r11
	jae	.Lcol1_store
.Lcol1_s:
	vmovsd	(%r8,%r11), %xmm0
	vmovsd	(%r9,%r11), %xmm1
	vmovsd	(%rcx,%r11), %xmm2
	vmulsd	%xmm8, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm2, %xmm7
	vaddsd	%xmm7, %xmm12, %xmm12
	vmovsd	%xmm0, (%r8,%r11)
	addq	$8, %r11
	cmpq	%r10, %r11
	jb	.Lcol1_s

.Lcol1_store:
	vmovsd	(%rsi,%rax,8), %xmm0
	vaddsd	%xmm12, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)

	addq	%r10, %rcx
	addq	$1, %rax
	cmpq	%rdx, %rax
	jl	.Lcol1_loop

.Lret:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	cross_accumulate, .-cross_accumulate
	.section	.note.GNU-stack,"",@progbits
