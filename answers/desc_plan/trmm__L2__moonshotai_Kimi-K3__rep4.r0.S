	.text
	.globl	trmm
	.type	trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes B := alpha * A^T * B, where A is an m x m unit lower triangular
 * matrix (diagonal taken as 1, only strictly lower part read) and B is an
 * m x n matrix overwritten in place.  Both matrices are row-major.
 *
 *	Bnew(i,j) = alpha * ( B(i,j) + sum_{k=i+1}^{m-1} A[k*m+i] * B(k,j) )
 *
 * Rows i are processed in increasing order; computing row i only reads
 * B rows k >= i, which have not been overwritten yet, so the in-place
 * update is safe.
 *
 * System V arguments: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Register use:
 *   rbx  = i (row index)		r12  = &B[i*n]		(B row i)
 *   r13  = 8*n (B row stride)		r14  = 8*m		(A row stride)
 *   r15  = &A[(i+1)*m + i]		r8   = j	(column index)
 *   r9   = m-i-1 (k loop count)	r10  = &A[k*m+i]	(k loop)
 *   r11  = &B[k*n + j] (k loop)	rax  = scratch
 *   ymm14 = alpha in all 4 lanes (xmm14 low lane used for scalar tail)
 *   ymm0/xmm0 = accumulator, ymm1/xmm1 = A(k,i), ymm2/xmm2 = product
 */

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r13
	shlq	$3, %r13			/* r13 = 8*n : B row stride */
	movq	%rdi, %r14
	shlq	$3, %r14			/* r14 = 8*m : A row stride */

	movq	%rcx, %r12			/* r12 = &B[0] (row 0) */
	leaq	(%rdx,%r14), %r15		/* r15 = &A[m] = &A[(0+1)*m + 0] */
	xorl	%ebx, %ebx			/* i = 0 */

	/* ymm14 = alpha broadcast to all four 64-bit lanes */
	vmovddup %xmm0, %xmm14			/* xmm14 = {alpha, alpha} */
	vinsertf128 $1, %xmm14, %ymm14, %ymm14	/* ymm14 = {alpha, alpha, alpha, alpha} */

	testq	%rdi, %rdi			/* guard in case m <= 0 */
	jle	.Ldone

.Louter:
	xorl	%r8d, %r8d			/* j = 0 */

	/* ---- vector loop over columns: 4 doubles per iteration ---- */
.Lvcheck:
	movq	%rsi, %rax
	subq	%r8, %rax
	cmpq	$4, %rax
	jl	.Ltail				/* fewer than 4 columns left */

	vmovupd	(%r12,%r8,8), %ymm0		/* acc = B(i, j..j+3) */
	movq	%r15, %r10			/* r10 = &A[(i+1)*m + i] */
	leaq	(%r12,%r8,8), %r11
	addq	%r13, %r11			/* r11 = &B[(i+1)*n + j] */
	movq	%rdi, %r9
	subq	%rbx, %r9
	decq	%r9				/* r9 = m - i - 1 */
	testq	%r9, %r9
	jle	.Lvscale			/* no k terms (i == m-1) */
.Lvk:
	vbroadcastsd (%r10), %ymm1		/* ymm1 = A(k,i) in all lanes */
	vmulpd	(%r11), %ymm1, %ymm2		/* ymm2 = A(k,i) * B(k, j..j+3) */
	vaddpd	%ymm2, %ymm0, %ymm0		/* acc += product */
	addq	%r14, %r10			/* next A row, same column i */
	addq	%r13, %r11			/* next B row, same column j */
	decq	%r9
	jne	.Lvk
.Lvscale:
	vmulpd	%ymm14, %ymm0, %ymm0		/* acc *= alpha */
	vmovupd	%ymm0, (%r12,%r8,8)		/* store B(i, j..j+3) */
	addq	$4, %r8
	jmp	.Lvcheck

	/* ---- scalar tail over remaining columns (n mod 4) ---- */
.Ltail:
	cmpq	%rsi, %r8
	jge	.Lnext				/* row finished */
	vmovsd	(%r12,%r8,8), %xmm0		/* acc = B(i,j) */
	movq	%r15, %r10			/* r10 = &A[(i+1)*m + i] */
	leaq	(%r12,%r8,8), %r11
	addq	%r13, %r11			/* r11 = &B[(i+1)*n + j] */
	movq	%rdi, %r9
	subq	%rbx, %r9
	decq	%r9				/* r9 = m - i - 1 */
	testq	%r9, %r9
	jle	.Ltscale			/* no k terms */
.Ltk:
	vmovsd	(%r10), %xmm1			/* xmm1 = A(k,i) */
	vmulsd	(%r11), %xmm1, %xmm2		/* xmm2 = A(k,i) * B(k,j) */
	vaddsd	%xmm2, %xmm0, %xmm0		/* acc += product */
	addq	%r14, %r10
	addq	%r13, %r11
	decq	%r9
	jne	.Ltk
.Ltscale:
	vmulsd	%xmm14, %xmm0, %xmm0		/* acc *= alpha (low lane) */
	vmovsd	%xmm0, (%r12,%r8,8)		/* store B(i,j) */
	incq	%r8
	jmp	.Ltail

.Lnext:
	addq	%r13, %r12			/* advance to B row i+1 */
	addq	%r14, %r15
	addq	$8, %r15			/* r15 += (m+1)*8 : next column start in A */
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
