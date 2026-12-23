	.text
	.globl	cholesky
	.type	cholesky, @function

/*
 * long cholesky(long n, double *A)
 *   rdi = n, rsi = A (row-major, in place, lower triangle used)
 *   Returns 0 on success, or j+1 if the matrix is not positive definite at column j.
 *
 * Register use:
 *   r12 = pointer to row j
 *   r13 = pointer to row i
 *   r8  = n
 *   r10 = j
 *   r14 = i
 *   r11 = row stride in bytes (n*8)
 *   rcx = k (inner index)
 *   xmm0 = accumulator, xmm1 = d / s, xmm2 = temporary, xmm3 = 0.0
 */

cholesky:
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rsi, %r12		/* row j pointer = A */
	movq	%rdi, %r8		/* n */
	movq	%r8, %r11
	shlq	$3, %r11		/* stride = n*8 bytes */
	xorl	%r10d, %r10d		/* j = 0 */
	xorpd	%xmm3, %xmm3		/* xmm3 = 0.0 */

.Louter:
	cmpq	%r8, %r10
	jge	.Lok

	/* sum = sum_{k<j} A[j][k]^2 */
	xorpd	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Ldot:
	cmpq	%r10, %rcx
	jge	.Ldotdone
	movsd	(%r12,%rcx,8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Ldot
.Ldotdone:
	/* d = A[j][j] - sum */
	movsd	(%r12,%r10,8), %xmm1
	subsd	%xmm0, %xmm1
	/* if !(d > 0) fail; also catches NaN */
	ucomisd	%xmm3, %xmm1
	jbe	.Lfail
	sqrtsd	%xmm1, %xmm1		/* xmm1 = s = sqrt(d) */
	movsd	%xmm1, (%r12,%r10,8)	/* A[j][j] = s */

	/* rows i = j+1 .. n-1 */
	leaq	1(%r10), %r14
	leaq	(%r12,%r11), %r13	/* row i pointer = row j + stride */
.Lirow:
	cmpq	%r8, %r14
	jge	.Lnextj

	/* sum = sum_{k<j} A[i][k] * A[j][k] */
	xorpd	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Lk:
	cmpq	%r10, %rcx
	jge	.Lkdone
	movsd	(%r13,%rcx,8), %xmm2
	mulsd	(%r12,%rcx,8), %xmm2
	addsd	%xmm2, %xmm0
	incq	%rcx
	jmp	.Lk
.Lkdone:
	/* A[i][j] = (A[i][j] - sum) / s */
	movsd	(%r13,%r10,8), %xmm2
	subsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	%xmm2, (%r13,%r10,8)

	incq	%r14
	addq	%r11, %r13
	jmp	.Lirow

.Lnextj:
	incq	%r10
	addq	%r11, %r12
	jmp	.Louter

.Lok:
	xorl	%eax, %eax
	jmp	.Lret

.Lfail:
	leaq	1(%r10), %rax

.Lret:
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	cholesky, .-cholesky

	.section .note.GNU-stack,"",@progbits
