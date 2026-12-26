/* gemm: C = beta*C ; then for each k: C += alpha*A[i][k]*B[k][:]
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 * rcx = C, r8 = A, r9 = B
 *
 * x86-64 System V, AVX/AVX2 only (no AVX-512, no FMA).
 */

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm14		/* alpha splat */
	vbroadcastsd	%xmm1, %ymm15		/* beta  splat */

	movq	%rcx, %r13			/* r13 = C row pointer   */
	movq	%r8,  %r14			/* r14 = running A ptr   */
	leaq	0(,%rsi,8), %rbx		/* rbx = nj*8 (row bytes)*/
	leaq	(%rbx,%rbx,2), %r12		/* r12 = 3*nj*8          */
	movq	%rdi, %r15			/* r15 = i counter       */

/* ======================= row loop ======================= */
.Li_loop:

/* ---- C[i][*] *= beta ---- */
	movq	%r13, %rax
	movq	%rsi, %rbp
.Lsc8:
	cmpq	$8, %rbp
	jb	.Lsc4
	vmulpd	(%rax), %ymm15, %ymm0
	vmulpd	32(%rax), %ymm15, %ymm1
	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm1, 32(%rax)
	addq	$64, %rax
	subq	$8, %rbp
	jmp	.Lsc8
.Lsc4:
	cmpq	$4, %rbp
	jb	.Lsc1
	vmulpd	(%rax), %ymm15, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %rbp
.Lsc1:
	testq	%rbp, %rbp
	jz	.Lk_init
.Lsc1_loop:
	vmulsd	(%rax), %xmm15, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%rbp
	jnz	.Lsc1_loop

/* ---- k loop ---- */
.Lk_init:
	movq	%rdx, %r10			/* k remaining */
	movq	%r9,  %r11			/* B row ptr   */

/* ---------------- 4 k's at a time ---------------- */
.Lk4_loop:
	cmpq	$4, %r10
	jb	.Lk1_init

	vbroadcastsd	(%r14),   %ymm8
	vbroadcastsd	8(%r14),  %ymm9
	vbroadcastsd	16(%r14), %ymm10
	vbroadcastsd	24(%r14), %ymm11
	vmulpd	%ymm14, %ymm8,  %ymm8		/* t0 = alpha*A[i][k+0] */
	vmulpd	%ymm14, %ymm9,  %ymm9
	vmulpd	%ymm14, %ymm10, %ymm10
	vmulpd	%ymm14, %ymm11, %ymm11

	movq	%r13, %rax			/* C ptr */
	movq	%r11, %rcx			/* B ptr */
	movq	%rsi, %rbp			/* j remaining */

.Lk4_j8:
	cmpq	$8, %rbp
	jb	.Lk4_j4
	vmovupd	(%rax), %ymm0
	vmovupd	32(%rax), %ymm1

	vmulpd	(%rcx), %ymm8, %ymm2
	vmulpd	32(%rcx), %ymm8, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1

	vmulpd	(%rcx,%rbx), %ymm9, %ymm2
	vmulpd	32(%rcx,%rbx), %ymm9, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1

	vmulpd	(%rcx,%rbx,2), %ymm10, %ymm2
	vmulpd	32(%rcx,%rbx,2), %ymm10, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1

	vmulpd	(%rcx,%r12), %ymm11, %ymm2
	vmulpd	32(%rcx,%r12), %ymm11, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1

	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm1, 32(%rax)
	addq	$64, %rax
	addq	$64, %rcx
	subq	$8, %rbp
	jmp	.Lk4_j8

.Lk4_j4:
	cmpq	$4, %rbp
	jb	.Lk4_j1
	vmovupd	(%rax), %ymm0
	vmulpd	(%rcx), %ymm8, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	(%rcx,%rbx), %ymm9, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	(%rcx,%rbx,2), %ymm10, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	(%rcx,%r12), %ymm11, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %rbp

.Lk4_j1:
	testq	%rbp, %rbp
	jz	.Lk4_next
.Lk4_j1_loop:
	vmovsd	(%rax), %xmm0
	vmulsd	(%rcx), %xmm8, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	(%rcx,%rbx), %xmm9, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	(%rcx,%rbx,2), %xmm10, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	(%rcx,%r12), %xmm11, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	addq	$8, %rcx
	decq	%rbp
	jnz	.Lk4_j1_loop

.Lk4_next:
	addq	$32, %r14			/* advance A by 4 */
	leaq	(%r11,%rbx,4), %r11		/* advance B by 4 rows */
	subq	$4, %r10
	jmp	.Lk4_loop

/* ---------------- leftover k's, one at a time ---------------- */
.Lk1_init:
	testq	%r10, %r10
	jz	.Li_next

.Lk1_loop:
	vbroadcastsd	(%r14), %ymm8
	vmulpd	%ymm14, %ymm8, %ymm8		/* t = alpha*A[i][k] */

	movq	%r13, %rax
	movq	%r11, %rcx
	movq	%rsi, %rbp

.Lk1_j8:
	cmpq	$8, %rbp
	jb	.Lk1_j4
	vmulpd	(%rcx), %ymm8, %ymm2
	vmulpd	32(%rcx), %ymm8, %ymm3
	vaddpd	(%rax), %ymm2, %ymm2
	vaddpd	32(%rax), %ymm3, %ymm3
	vmovupd	%ymm2, (%rax)
	vmovupd	%ymm3, 32(%rax)
	addq	$64, %rax
	addq	$64, %rcx
	subq	$8, %rbp
	jmp	.Lk1_j8

.Lk1_j4:
	cmpq	$4, %rbp
	jb	.Lk1_j1
	vmulpd	(%rcx), %ymm8, %ymm2
	vaddpd	(%rax), %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)
	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %rbp

.Lk1_j1:
	testq	%rbp, %rbp
	jz	.Lk1_next
.Lk1_j1_loop:
	vmulsd	(%rcx), %xmm8, %xmm2
	vaddsd	(%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)
	addq	$8, %rax
	addq	$8, %rcx
	decq	%rbp
	jnz	.Lk1_j1_loop

.Lk1_next:
	addq	$8, %r14			/* advance A by 1 */
	addq	%rbx, %r11			/* advance B by 1 row */
	decq	%r10
	jnz	.Lk1_loop

.Li_next:
	addq	%rbx, %r13			/* next C row */
	decq	%r15
	jnz	.Li_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
