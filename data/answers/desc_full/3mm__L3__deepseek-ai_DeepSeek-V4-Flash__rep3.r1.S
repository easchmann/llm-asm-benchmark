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
	subq	$88, %rsp

	/* arguments in SysV: 
	 * rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm,
	 * r9=E, then stack: A, B, F, C, D, G
	 */
	movq	%rdi, -56(%rbp)	/* ni */
	movq	%rsi, -64(%rbp)	/* nj */
	movq	%rdx, -72(%rbp)	/* nk */
	movq	%rcx, -80(%rbp)	/* nl */
	movq	%r8, -88(%rbp)	/* nm */
	movq	%r9, -48(%rbp)	/* E */

	/* load pointers from stack (after rbp, saved regs, return addr) */
	movq	16(%rbp), %rax	/* A */
	movq	%rax, -40(%rbp)
	movq	24(%rbp), %rax	/* B */
	movq	%rax, -32(%rbp)
	movq	32(%rbp), %rax	/* F */
	movq	%rax, -24(%rbp)
	movq	40(%rbp), %rax	/* C */
	movq	%rax, -16(%rbp)
	movq	48(%rbp), %rax	/* D */
	movq	%rax, -8(%rbp)
	movq	56(%rbp), %rax	/* G */
	movq	%rax, 0(%rbp)

	/* Step 1: compute E = A * B  (ni x nj) */
	movq	-56(%rbp), %rdi	/* ni */
	movq	-64(%rbp), %rsi	/* nj */
	movq	-72(%rbp), %rdx	/* nk */
	movq	-48(%rbp), %rcx	/* E */
	movq	-40(%rbp), %r8	/* A */
	movq	-32(%rbp), %r9	/* B */
	call	matmul_inner

	/* Step 2: compute F = C * D  (nj x nl) */
	movq	-64(%rbp), %rdi	/* nj */
	movq	-80(%rbp), %rsi	/* nl */
	movq	-88(%rbp), %rdx	/* nm */
	movq	-24(%rbp), %rcx	/* F */
	movq	-16(%rbp), %r8	/* C */
	movq	-8(%rbp), %r9	/* D */
	call	matmul_inner

	/* Step 3: compute G = E * F  (ni x nl) */
	movq	-56(%rbp), %rdi	/* ni */
	movq	-80(%rbp), %rsi	/* nl */
	movq	-64(%rbp), %rdx	/* nj */
	movq	0(%rbp), %rcx	/* G */
	movq	-48(%rbp), %r8	/* E */
	movq	-24(%rbp), %r9	/* F */
	call	matmul_inner

	addq	$88, %rsp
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
	subq	$8, %rsp

	movq	%rdi, %r12	/* m */
	movq	%rsi, %r13	/* n */
	movq	%rdx, %r14	/* k */
	movq	%rcx, %r15	/* C */
	movq	%r8, %rbx	/* A */
	movq	%r9, %rcx	/* B */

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

	/* stride for B columns: nk * 8 bytes */
	movq	%r14, %rax
	shlq	$3, %rax	/* k*8 */

	/* vector loop for k elements (4 at a time) */
	movq	%r14, %rsi
	shrq	$2, %rsi	/* rsi = k/4 */
	shlq	$2, %rsi	/* rsi = (k/4)*4 */
	movq	%rsi, -8(%rbp)	/* save vector count */
	xorq	%rsi, %rsi	/* reset counter */

.Lk_vector:
	cmpq	-8(%rbp), %rsi
	jge	.Lk_scalar
	vmovupd	(%r11,%rsi,8), %ymm1
	vmovupd	(%rdx,%rsi,8), %ymm2
	vfmadd231pd	%ymm1, %ymm2, %ymm0
	addq	$4, %rsi
	jmp	.Lk_vector

.Lk_scalar:
	movq	%rsi, %r10	/* start point for scalar */
	cmpq	%r14, %r10
	jge	.Lk_done
	vmovsd	(%r11,%r10,8), %xmm1
	vmovsd	(%rdx,%r10,8), %xmm2
	vfmadd231sd	%xmm1, %xmm2, %xmm0
	incq	%r10
	jmp	.Lk_scalar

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
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
