	.text
	.globl	cholesky
	.type	cholesky, @function

/*
 * long cholesky(long n, double *A)
 *
 * Register usage:
 *   rdi  = n
 *   rsi  = A
 *   rdx  = row stride in bytes (n * 8)
 *   r8   = i, the row currently being factored
 *   r9   = j, the current column within row i
 *   r10  = dot-product index
 *   r11  = address of row i
 *   rax  = address of row j during off-diagonal calculations
 */
cholesky:
	movq	%rdi, %rdx
	shlq	$3, %rdx
	movq	%rsi, %r11
	xorl	%r8d, %r8d

.Lrow_loop:
	/* Compute L[i,j] for j = 0, ..., i-1. */
	movq	%rsi, %rax		/* row j = row 0 */
	xorl	%r9d, %r9d
	testq	%r8, %r8
	je	.Ldiagonal

.Loff_diagonal:
	/* Start with the original lower-triangular entry A[i,j]. */
	movsd	(%r11,%r9,8), %xmm0

	/* xmm0 -= sum_{p=0}^{j-1} L[i,p] * L[j,p]. */
	xorl	%r10d, %r10d
	testq	%r9, %r9
	je	.Loff_dot_done

.Loff_dot_loop:
	movsd	(%r11,%r10,8), %xmm1
	mulsd	(%rax,%r10,8), %xmm1
	subsd	%xmm1, %xmm0
	incq	%r10
	cmpq	%r9, %r10
	jb	.Loff_dot_loop

.Loff_dot_done:
	/* The diagonal entry of row j is L[j,j]. */
	divsd	(%rax,%r9,8), %xmm0
	movsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	addq	%rdx, %rax		/* advance to the next row j */
	cmpq	%r8, %r9
	jb	.Loff_diagonal

.Ldiagonal:
	/* Compute the prospective diagonal entry L[i,i]. */
	movsd	(%r11,%r8,8), %xmm0

	/* xmm0 -= sum_{p=0}^{i-1} L[i,p]^2. */
	xorl	%r10d, %r10d
	testq	%r8, %r8
	je	.Ldiagonal_test

.Ldiagonal_dot_loop:
	movsd	(%r11,%r10,8), %xmm1
	mulsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	incq	%r10
	cmpq	%r8, %r10
	jb	.Ldiagonal_dot_loop

.Ldiagonal_test:
	/* Fail for nonpositive values, and also for an unordered NaN. */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lnot_positive_definite

	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r11,%r8,8)

	incq	%r8
	addq	%rdx, %r11
	cmpq	%rdi, %r8
	jb	.Lrow_loop

	xorl	%eax, %eax		/* successful factorisation */
	ret

.Lnot_positive_definite:
	leaq	1(%r8), %rax		/* failing block has size i+1 */
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
