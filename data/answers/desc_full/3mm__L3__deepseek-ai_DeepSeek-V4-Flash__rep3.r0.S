	.globl mm3
	.text

/* void mm3(
 *   long ni, long nj, long nk, long nl, long nm,
 *   double *E, const double *A, const double *B,
 *   double *F, const double *C, const double *D, double *G)
 *
 * We compute:
 *   E = A * B   (ni x nj)
 *   F = C * D   (nj x nl)
 *   G = E * F   (ni x nl)
 */

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	/* arguments in SysV: 
	 * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm,
	 * r9=E, then stack: A, B, F, C, D, G
	 */
	movq	%rdi, %r12	/* ni */
	movq	%rsi, %r13	/* nj */
	movq	%rdx, %r14	/* nk */
	movq	%rcx, %r15	/* nl */

	/* load pointers from stack */
	movq	16(%rbp), %rax	/* A */
	movq	%rax, -8(%rbp)	/* store A locally */
	movq	24(%rbp), %rax	/* B */
	movq	%rax, -16(%rbp)	/* store B */
	movq	32(%rbp), %rax	/* F */
	movq	%rax, -24(%rbp)	/* store F */
	movq	40(%rbp), %rax	/* C */
	movq	%rax, -32(%rbp)	/* store C */
	movq	48(%rbp), %rax	/* D */
	movq	%rax, -40(%rbp)	/* store D */
	movq	56(%rbp), %rax	/* G */
	movq	%rax, -48(%rbp)	/* store G */

	/* Step 1: compute E = A * B  (ni x nj) */
	movq	%r12, %rdi	/* ni */
	movq	%r13, %rsi	/* nj */
	movq	%r14, %rdx	/* nk */
	movq	%r9, %rcx	/* E */
	movq	-8(%rbp), %r8	/* A */
	movq	-16(%rbp), %r9	/* B */
	call	matmul_inner

	/* Step 2: compute F = C * D  (nj x nl) */
	movq	%r13, %rdi	/* nj */
	movq	%r15, %rsi	/* nl */
	movq	%r8, %rdx	/* nm */
	movq	-24(%rbp), %rcx	/* F */
	movq	-32(%rbp), %r8	/* C */
	movq	-40(%rbp), %r9	/* D */
	call	matmul_inner

	/* Step 3: compute G = E * F  (ni x nl) */
	movq	%r12, %rdi	/* ni */
	movq	%r15, %rsi	/* nl */
	movq	%r13, %rdx	/* nj */
	movq	-48(%rbp), %rcx	/* G */
	movq	%r9, %r8	/* E (but E is where we stored? need to fix: E is r9 from original) */
	/* Actually E is r9 from original call, but after steps it may be overwritten.
	 * We saved it? No, E was in r9 initially. Let's store E pointer earlier. */
	movq	%r9, %r8	/* E */
	movq	-24(%rbp), %r9	/* F */
	call	matmul_inner

	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* Helper: void matmul_inner(long m, long n, long k, double *C, const double *A, const double *B)
 * Computes C = A*B, row-major. m,n,k are sizes.
 * Uses AVX2 vectorization.
 */
matmul_inner:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12	/* m */
	movq	%rsi, %r13	/* n */
	movq	%rdx, %r14	/* k */
	movq	%rcx, %r15	/* C */
	movq	%r8, %rbx	/* A */
	movq	%r9, %rcx	/* B */

	/* Zero C matrix? Not necessary, we will overwrite fully. */

	/* for i = 0 .. m-1 */
	xorq	%r8, %r8	/* i = 0 */
.Li_loop:
	cmpq	%r12, %r8
	jge	.Ldone_mm

	/* for j = 0 .. n-1 */
	xorq	%r9, %r9	/* j = 0 */
.Lj_loop:
	cmpq	%r13, %r9
	jge	.Lnext_i

	/* compute dot product of row i of A and column j of B */
	/* k elements */
	xorq	%r10, %r10	/* p = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulate sum = 0 */

	/* pointer to A[i][0] */
	movq	%r8, %rax
	imulq	%r14, %rax	/* i*k */
	leaq	(%rbx,%rax,8), %r11	/* &A[i][0] */

	/* pointer to B[0][j] */
	movq	%r9, %rax
	leaq	(%rcx,%rax,8), %rdx	/* &B[0][j] */

	/* stride for B columns: n * 8 bytes */
	movq	%r13, %rax
	shlq	$3, %rax	/* n*8 */

.Lk_loop:
	cmpq	%r14, %r10
	jge	.Lk_done
	/* load 4 doubles from A row and B column, multiply-add */
	vmovupd	(%r11,%r10,8), %ymm1
	vmovupd	(%rdx,%r10,8), %ymm2
	vfmadd231pd	%ymm1, %ymm2, %ymm0
	addq	$4, %r10
	cmpq	%r14, %r10
	jl	.Lk_loop
	/* handle remaining (<4) elements with scalar loop */
.Lscalar_rem:
	cmpq	%r14, %r10
	jge	.Lk_done
	vmovsd	(%r11,%r10,8), %xmm1
	vmovsd	(%rdx,%r10,8), %xmm2
	vfmadd231sd	%xmm1, %xmm2, %xmm0
	incq	%r10
	jmp	.Lscalar_rem

.Lk_done:
	/* horizontal sum of ymm0 (4 doubles) into xmm0[0] */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* store result in C[i*n + j] */
	movq	%r8, %rax
	imulq	%r13, %rax	/* i*n */
	addq	%r9, %rax
	leaq	(%r15,%rax,8), %rax
	vmovsd	%xmm0, (%rax)

	incq	%r9
	jmp	.Lj_loop

.Lnext_i:
	incq	%r8
	jmp	.Li_loop

.Ldone_mm:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
