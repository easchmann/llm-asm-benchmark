	.text
	.globl	trmm
	.type	trmm, @function

/*
 *  void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *  B := alpha * A^T * B     with A unit lower triangular (m x m),
 *                           B m x n, both row-major.
 *
 *  (A^T*B)[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
 *
 *  Rows are produced for increasing i; row i only reads rows k > i,
 *  which have not been modified yet, so the update can be done in place.
 *
 *  arguments: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Ldone
	testq	%rsi, %rsi
	jle	.Ldone

	vbroadcastsd %xmm0, %ymm15	/* alpha in all lanes            */

	movq	%rsi, %r8
	shlq	$3, %r8			/* r8 = n*8 : B row stride       */
	movq	%rdi, %r9
	shlq	$3, %r9			/* r9 = m*8 : A row stride       */

	xorq	%r10, %r10		/* i = 0                         */
	movq	%rcx, %r11		/* &B[i][0]                      */
	movq	%rdx, %rbx		/* &A[i][i]                      */

/* ------------------------------ i loop ------------------------------ */
.Louter:
	movq	%rdi, %r15
	subq	%r10, %r15
	decq	%r15			/* r15 = m-i-1 = # of k steps    */

	movq	%rsi, %r12		/* columns remaining             */
	movq	%r11, %r13		/* &B[i][j]                      */

/* --------------------------- 8 columns ------------------------------ */
.Lcol8:
	cmpq	$8, %r12
	jl	.Lcol4

	vmovupd	(%r13), %ymm0
	vmovupd	32(%r13), %ymm1
	testq	%r15, %r15
	jle	.Lsto8

	movq	%r15, %rax
	leaq	(%r13,%r8), %rbp		/* &B[i+1][j]            */
	leaq	(%rbx,%r9), %r14		/* &A[i+1][i]            */
.Lk8:
	vbroadcastsd (%r14), %ymm2
	vmovupd	(%rbp), %ymm3
	vmovupd	32(%rbp), %ymm4
	vmulpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm1, %ymm1
	addq	%r9, %r14
	addq	%r8, %rbp
	decq	%rax
	jnz	.Lk8
.Lsto8:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, (%r13)
	vmovupd	%ymm1, 32(%r13)
	addq	$64, %r13
	subq	$8, %r12
	jmp	.Lcol8

/* --------------------------- 4 columns ------------------------------ */
.Lcol4:
	cmpq	$4, %r12
	jl	.Lcol1

	vmovupd	(%r13), %ymm0
	testq	%r15, %r15
	jle	.Lsto4

	movq	%r15, %rax
	leaq	(%r13,%r8), %rbp
	leaq	(%rbx,%r9), %r14
.Lk4:
	vbroadcastsd (%r14), %ymm2
	vmovupd	(%rbp), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	%r9, %r14
	addq	%r8, %rbp
	decq	%rax
	jnz	.Lk4
.Lsto4:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13)
	addq	$32, %r13
	subq	$4, %r12
	jmp	.Lcol4

/* ------------------------ remaining columns ------------------------- */
.Lcol1:
	testq	%r12, %r12
	jle	.Lnext
.Lcol1l:
	vmovsd	(%r13), %xmm0
	testq	%r15, %r15
	jle	.Lsto1

	movq	%r15, %rax
	leaq	(%r13,%r8), %rbp
	leaq	(%rbx,%r9), %r14
.Lk1:
	vmovsd	(%r14), %xmm2
	vmulsd	(%rbp), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	%r9, %r14
	addq	%r8, %rbp
	decq	%rax
	jnz	.Lk1
.Lsto1:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13)
	addq	$8, %r13
	decq	%r12
	jnz	.Lcol1l

/* ---------------------------- next row ------------------------------ */
.Lnext:
	addq	%r8, %r11		/* B row i+1                     */
	leaq	8(%rbx,%r9), %rbx	/* &A[i+1][i+1]                  */
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Louter

	vzeroupper
.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
