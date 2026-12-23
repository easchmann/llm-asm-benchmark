	.text
	.globl	trmm
	.type	trmm, @function

/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * System V AMD64 ABI:   rdi = m,  rsi = n,  xmm0 = alpha,  rdx = A,  rcx = B
 *
 *   A : m x m, row-major, unit lower triangular (only A[k][i] with k > i used,
 *       A[i][i] == 1; everything else is ignored)
 *   B : m x n, row-major, input and output
 *
 *   B := alpha * (A^T) * B
 *
 *   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Rows of B are produced for i = 0 .. m-1 in increasing order.  While row i is
 * being built, the rows k > i are still untouched, hence the update may be done
 * in place.  Row i is accumulated into memory and multiplied by alpha at the end.
 *
 * Register usage:
 *   r8  = 8*n         (row stride of B)
 *   r9  = 8*m         (row stride of A)
 *   r10 = n/4         (number of 4-wide YMM blocks in a row)
 *   r11 = n&3         (number of leftover scalars in a row)
 *   r15 = B + m*8*n   (one past the end of B)
 *   rbx = &B[i][0]                 r12 = &B[k][0]
 *   r13 = &A[k][i]                 r14 = &A[i+1][i]
 *   ymm15 / xmm12 = alpha          ymm14 / xmm13 = A[k][i]
 *   rax, rcx = loop counters  (rcx also holds the byte offset in the row)
 */
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* alpha: scalar copy and 4-lane broadcast */
	vmovapd		%xmm0, %xmm12
	vbroadcastsd	%xmm0, %ymm15

	/* row strides of B and A */
	movq	%rsi, %r8
	shlq	$3, %r8			/* r8 = 8*n */
	movq	%rdi, %r9
	shlq	$3, %r9			/* r9 = 8*m */

	/* r15 = one past the end of B = B + m*(8n) */
	movq	%rdi, %r15
	imulq	%r8, %r15
	leaq	(%rcx,%r15), %r15

	/* vector / scalar partition of a row */
	movq	%rsi, %r10
	shrq	$2, %r10		/* r10 = n/4 */
	movq	%rsi, %r11
	andq	$3, %r11		/* r11 = n%4 */

	movq	%rcx, %rbx		/* rbx = &B[0][0] */
	movq	%rdx, %r14
	leaq	(%r14,%r9), %r14	/* r14 = &A[1][0], i.e. &A[i+1][i] with i=0 */

/* ------------------------------------------------------------------ rows */
.L.row:
	cmpq	%r15, %rbx
	je	.L.done			/* every row of B is finished */

	leaq	(%rbx,%r8), %r12	/* r12 = &B[i+1][0] */
	movq	%r14, %r13		/* r13 = &A[i+1][i] */

	cmpq	%r15, %r12
	je	.L.scale		/* i + 1 == m : nothing to accumulate */

/* ------------------------------------------------ k = i+1 .. m-1  (A col i) */
.L.k:
	vmovsd		(%r13), %xmm13		/* a = A[k][i] */
	vbroadcastsd	%xmm13, %ymm14		/* a -> ymm14 */

	xorq	%rcx, %rcx
	movq	%r10, %rax
	testq	%rax, %rax
	jz	.L.acc.scalar

	/* B[i][j..j+3] += a * B[k][j..j+3] */
.L.acc:
	vmovupd	(%rbx,%rcx), %ymm0
	vmovupd	(%r12,%rcx), %ymm1
	vmulpd	%ymm14, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vmovupd	%ymm0, (%rbx,%rcx)
	addq	$32, %rcx
	decq	%rax
	jnz	.L.acc

.L.acc.scalar:
	movq	%r11, %rax
	testq	%rax, %rax
	jz	.L.k.next

.L.acc.s:
	vmovsd	(%rbx,%rcx), %xmm0
	vmovsd	(%r12,%rcx), %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm0
	vmovsd	%xmm0, (%rbx,%rcx)
	addq	$8, %rcx
	decq	%rax
	jnz	.L.acc.s

.L.k.next:
	addq	%r9, %r13		/* next row of A, same column i */
	addq	%r8, %r12		/* next row of B */
	cmpq	%r15, %r12
	jne	.L.k

/* ------------------------------------------------------ B[i][*] *= alpha */
.L.scale:
	xorq	%rcx, %rcx
	movq	%r10, %rax
	testq	%rax, %rax
	jz	.L.scale.scalar

.L.scale.v:
	vmovupd	(%rbx,%rcx), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%rcx)
	addq	$32, %rcx
	decq	%rax
	jnz	.L.scale.v

.L.scale.scalar:
	movq	%r11, %rax
	testq	%rax, %rax
	jz	.L.row.next

.L.scale.s:
	vmovsd	(%rbx,%rcx), %xmm0
	vmulsd	%xmm12, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rcx)
	addq	$8, %rcx
	decq	%rax
	jnz	.L.scale.s

.L.row.next:
	addq	%r8, %rbx		/* &B[i][0] -> &B[i+1][0] */
	leaq	8(%r14,%r9), %r14	/* &A[i+1][i] -> &A[i+2][i+1] */
	jmp	.L.row

/* ------------------------------------------------------------------ done */
.L.done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
