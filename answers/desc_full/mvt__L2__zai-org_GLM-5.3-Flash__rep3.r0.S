/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * Computes:
 *   x1[i] += sum_j A[i][j] * y_1[j]          (x1 = x1 + A  * y_1)
 *   x2[j] += sum_i A[i][j] * y_2[i]          (x2 = x2 + A^T * y_2)
 *
 * A is n x n, row-major: A[i*n + j].
 *
 * Strategy:
 *   Part 1: for each row i, compute the dot product of row i with y_1
 *           (4-element AVX vector loop + scalar tail) and add it to x1[i].
 *   Part 2: for each row i, the transpose product x2 += A^T y_2 is
 *           accumulated row-wise: x2[0..n-1] += y_2[i] * A[i][0..n-1].
 *           This keeps all memory accesses sequential (fast).
 *
 * GNU assembler, AT&T syntax, System V AMD64, AVX (no AVX-512).
 */

	.text
	.globl	mvt
	.type	mvt, @function
	.p2align 4
mvt:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Set up register usage:
	 *   rbp = n
	 *   r12 = x1, r13 = x2, r14 = y_1, r15 = y_2
	 *   rbx = pointer to current row of A (advances by n doubles/row)
	 *   rax = row index i,  rcx/rdx = work pointer / element counter
	 *   r9 (A base) is preserved for later use
	 */
	movq	%rdi, %rbp		/* n                  */
	movq	%rsi, %r12		/* x1                 */
	movq	%rdx, %r13		/* x2                 */
	movq	%rcx, %r14		/* y_1                */
	movq	%r8,  %r15		/* y_2                */
	movq	%r9,  %rbx		/* &A[0]              */

/* ================= part 1: x1[i] += dot(A row i, y_1) ================= */
	xorl	%eax, %eax		/* i = 0 */
.Lp1_row:
	vxorpd	%ymm2, %ymm2, %ymm2	/* vector accumulator = 0    */
	vxorpd	%xmm3, %xmm3, %xmm3	/* scalar accumulator = 0    */
	movq	%r14, %rcx		/* y_1 cursor                */
	movq	%rbp, %rdx		/* j = n                     */
	cmpq	$4, %rdx
	jl	.Lp1_tail
	.p2align 4
.Lp1_vec:
	vmovupd	(%rbx), %ymm0		/* A[i][j..j+3]              */
	vmovupd	(%rcx), %ymm1		/* y_1[j..j+3]               */
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2
	addq	$32, %rbx
	addq	$32, %rcx
	subq	$4, %rdx
	cmpq	$4, %rdx
	jge	.Lp1_vec
.Lp1_tail:
	testq	%rdx, %rdx
	je	.Lp1_hsum
.Lp1_scal:
	vmovsd	(%rbx), %xmm0		/* A[i][j]                   */
	vmulsd	(%rcx), %xmm0, %xmm0	/* * y_1[j]                  */
	vaddsd	%xmm0, %xmm3, %xmm3
	addq	$8, %rbx
	addq	$8, %rcx
	decq	%rdx
	jne	.Lp1_scal
.Lp1_hsum:
	/* horizontal sum of the 4 vector lanes */
	vextractf128	$1, %ymm2, %xmm0	/* {a2, a3}            */
	vaddpd		%xmm2, %xmm0, %xmm0	/* {a0+a2, a1+a3}      */
	vmovhlps	%xmm0, %xmm0, %xmm1	/* low = a1+a3         */
	vaddsd		%xmm1, %xmm0, %xmm0	/* total               */
	vaddsd		%xmm3, %xmm0, %xmm0	/* + scalar tail       */
	vaddsd		(%r12,%rax,8), %xmm0, %xmm0 /* + x1[i] old    */
	vmovsd		%xmm0, (%r12,%rax,8)	/* store x1[i]         */
	incq	%rax
	cmpq	%rbp, %rax
	jl	.Lp1_row

/* ============ part 2: x2 += A^T y_2, accumulated row-wise ============ */
/*      row i: x2[0..n-1] += y_2[i] * A[i][0..n-1]                      */
	movq	%r9, %rbx		/* restart A at row 0        */
	xorl	%eax, %eax		/* i = 0 */
.Lp2_row:
	vbroadcastsd	(%r15,%rax,8), %ymm4	/* alpha = y_2[i]     */
	movq	%r13, %rcx		/* x2 cursor                 */
	movq	%rbp, %rdx		/* j = n                     */
	cmpq	$4, %rdx
	jl	.Lp2_tail
	.p2align 4
.Lp2_vec:
	vmovupd	(%rbx), %ymm0		/* A[i][j..j+3]              */
	vmovupd	(%rcx), %ymm1		/* x2[j..j+3]                */
	vmulpd	%ymm4, %ymm0, %ymm0	/* alpha * A[i][j..j+3]      */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx)		/* store back to x2          */
	addq	$32, %rbx
	addq	$32, %rcx
	subq	$4, %rdx
	cmpq	$4, %rdx
	jge	.Lp2_vec
.Lp2_tail:
	testq	%rdx, %rdx
	je	.Lp2_next
.Lp2_scal:
	vmovsd	(%rbx), %xmm0		/* A[i][j]                   */
	vmulsd	%xmm4, %xmm0, %xmm0	/* * y_2[i]                  */
	vaddsd	(%rcx), %xmm0, %xmm0	/* + x2[j]                   */
	vmovsd	%xmm0, (%rcx)		/* store x2[j]               */
	addq	$8, %rbx
	addq	$8, %rcx
	decq	%rdx
	jne	.Lp2_scal
.Lp2_next:
	incq	%rax
	cmpq	%rbp, %rax
	jl	.Lp2_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mvt, .-mvt
