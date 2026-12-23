	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	/* r9 = row stride in bytes, rcx = j, r8 = &A[j][0] */
	movq	%rdi, %r9
	shlq	$3, %r9
	xorl	%ecx, %ecx
	movq	%rsi, %r8

.Lcolumn_loop:
	/* xmm0 = A[j][j] - sum_{k<j} A[j][k]^2 */
	movsd	(%r8,%rcx,8), %xmm0
	xorl	%edx, %edx
	testq	%rcx, %rcx
	je	.Ldiagonal_ready

.Ldiagonal_sum:
	movsd	(%r8,%rdx,8), %xmm1
	mulsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	incq	%rdx
	cmpq	%rcx, %rdx
	jb	.Ldiagonal_sum

.Ldiagonal_ready:
	/* Reject zero, negative values, and NaNs. */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lnot_positive

	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r8,%rcx,8)
	movapd	%xmm0, %xmm2		/* xmm2 = A[j][j] */

	/* r10 = i, r11 = &A[i][0], starting with i = j + 1. */
	leaq	1(%rcx), %r10
	cmpq	%rdi, %r10
	jae	.Lnext_column
	movq	%r8, %r11
	addq	%r9, %r11

.Lrow_loop:
	/* xmm0 = A[i][j] - sum_{k<j} A[i][k] * A[j][k] */
	movsd	(%r11,%rcx,8), %xmm0
	xorl	%edx, %edx
	testq	%rcx, %rcx
	je	.Lrow_sum_ready

.Lrow_sum:
	movsd	(%r11,%rdx,8), %xmm1
	mulsd	(%r8,%rdx,8), %xmm1
	subsd	%xmm1, %xmm0
	incq	%rdx
	cmpq	%rcx, %rdx
	jb	.Lrow_sum

.Lrow_sum_ready:
	divsd	%xmm2, %xmm0
	movsd	%xmm0, (%r11,%rcx,8)

	incq	%r10
	addq	%r9, %r11
	cmpq	%rdi, %r10
	jb	.Lrow_loop

.Lnext_column:
	incq	%rcx
	addq	%r9, %r8
	cmpq	%rdi, %rcx
	jb	.Lcolumn_loop

	xorl	%eax, %eax
	ret

.Lnot_positive:
	leaq	1(%rcx), %rax
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
