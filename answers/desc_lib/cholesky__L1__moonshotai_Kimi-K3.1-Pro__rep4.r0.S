	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	movq	%rdi, %r8              /* r8 = n */
	leaq	(,%rdi,8), %r11        /* r11 = row stride in bytes */
	xorl	%r9d, %r9d             /* r9 = j */
	movq	%rsi, %r10             /* r10 = &A[j][0] */

.Lcolumn_loop:
	movsd	(%r10,%r9,8), %xmm0    /* xmm0 = A[j][j] */

	/* xmm1 = sum_{k=0}^{j-1} A[j][k]^2 */
	xorpd	%xmm1, %xmm1
	xorl	%ecx, %ecx
	testq	%r9, %r9
	jz	.Ldiagonal_sum_done

.Ldiagonal_sum_loop:
	movsd	(%r10,%rcx,8), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	incq	%rcx
	cmpq	%r9, %rcx
	jb	.Ldiagonal_sum_loop

.Ldiagonal_sum_done:
	subsd	%xmm1, %xmm0           /* xmm0 = d */

	/* Reject d <= 0 and unordered (NaN), i.e. everything for which
	   the condition d > 0 is false. */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lnot_positive_definite

	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r10,%r9,8)    /* A[j][j] = sqrt(d) */

	leaq	1(%r9), %rax           /* rax = i = j + 1 */
	cmpq	%r8, %rax
	jae	.Lcolumn_done
	leaq	(%r10,%r11), %rdx      /* rdx = &A[i][0] */

.Lrow_loop:
	movsd	(%rdx,%r9,8), %xmm2    /* xmm2 = A[i][j] */

	/* xmm1 = sum_{k=0}^{j-1} A[i][k] * A[j][k] */
	xorpd	%xmm1, %xmm1
	xorl	%ecx, %ecx
	testq	%r9, %r9
	jz	.Lrow_sum_done

.Lrow_sum_loop:
	movsd	(%rdx,%rcx,8), %xmm3
	mulsd	(%r10,%rcx,8), %xmm3
	addsd	%xmm3, %xmm1
	incq	%rcx
	cmpq	%r9, %rcx
	jb	.Lrow_sum_loop

.Lrow_sum_done:
	subsd	%xmm1, %xmm2
	divsd	%xmm0, %xmm2
	movsd	%xmm2, (%rdx,%r9,8)    /* store updated A[i][j] */

	incq	%rax
	addq	%r11, %rdx
	cmpq	%r8, %rax
	jb	.Lrow_loop

.Lcolumn_done:
	incq	%r9
	addq	%r11, %r10
	cmpq	%r8, %r9
	jb	.Lcolumn_loop

	xorl	%eax, %eax
	ret

.Lnot_positive_definite:
	leaq	1(%r9), %rax
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
