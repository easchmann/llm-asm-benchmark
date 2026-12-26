	.text
	.p2align	4
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	/* rdx = row stride in bytes (n * 8) */
	movq	%rdi, %rdx
	salq	$3, %rdx

	/* r8 = i */
	xorl	%r8d, %r8d

.Lloop_i:
	cmpq	%rdi, %r8
	jae	.Lsuccess

	/* r9 = &A[i*n] */
	movq	%r8, %r9
	imulq	%rdi, %r9
	salq	$3, %r9
	addq	%rsi, %r9

	/* r10 = j, r11 = &A[0] (&row j initially) */
	xorl	%r10d, %r10d
	movq	%rsi, %r11

.Lloop_j:
	cmpq	%r8, %r10
	ja	.Lnext_i

	/* xmm0 = A[i*n+j] */
	movsd	(%r9,%r10,8), %xmm0

	/* xmm0 -= sum_{k=0}^{j-1} L[i,k] * L[j,k] */
	xorl	%ecx, %ecx
.Lloop_k:
	cmpq	%r10, %rcx
	jae	.Ldot_done

	movsd	(%r9,%rcx,8), %xmm1
	mulsd	(%r11,%rcx,8), %xmm1
	subsd	%xmm1, %xmm0

	incq	%rcx
	jmp	.Lloop_k

.Ldot_done:
	cmpq	%r8, %r10
	jne	.Loff_diagonal

	/* Diagonal: proceed only if the Schur complement is strictly > 0. */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lpositive_complement

	/* Return i + 1: block 0 through i is not positive definite. */
	leaq	1(%r8), %rax
	ret

.Lpositive_complement:
	sqrtsd	%xmm0, %xmm0
	jmp	.Lstore_value

.Loff_diagonal:
	/* Divide by the completed diagonal element L[j,j]. */
	movsd	(%r11,%r10,8), %xmm1
	divsd	%xmm1, %xmm0

.Lstore_value:
	movsd	%xmm0, (%r9,%r10,8)

	incq	%r10
	addq	%rdx, %r11	/* advance r11 from row j to row j+1 */
	jmp	.Lloop_j

.Lnext_i:
	incq	%r8
	jmp	.Lloop_i

.Lsuccess:
	xorl	%eax, %eax
	ret
	.size	cholesky, .-cholesky

	.section	.note.GNU-stack,"",@progbits
