	.text
	.p2align 4
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	%rdx, %r14		/* ipiv */
	xorl	%ebp, %ebp		/* info = 0 */
	xorl	%r15d, %r15d		/* k = 0 */

.Louter_loop:
	cmpq	%r12, %r15
	jge	.Ldone

	/* p = k */
	movq	%r15, %rbx

	/* xmm1 = fabs(A[k*n + k]) */
	movq	%r15, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	movsd	(%r13,%rax,8), %xmm1
	andpd	.Labs_mask(%rip), %xmm1

	/* Find the pivot row. */
	leaq	1(%r15), %rcx		/* i = k + 1 */
.Lpivot_loop:
	cmpq	%r12, %rcx
	jge	.Lpivot_done

	movq	%rcx, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	movsd	(%r13,%rax,8), %xmm0
	andpd	.Labs_mask(%rip), %xmm0

	/* Skip if candidate is not strictly greater; also skips NaNs. */
	ucomisd	%xmm1, %xmm0
	jbe	.Lkeep_pivot
	movq	%rcx, %rbx
	movapd	%xmm0, %xmm1
.Lkeep_pivot:
	incq	%rcx
	jmp	.Lpivot_loop

.Lpivot_done:
	movq	%rbx, (%r14,%r15,8)	/* ipiv[k] = p */

	/* r8 = &A[k*n] */
	movq	%r15, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r8

	/* xmm1 = A[p*n + k] */
	movq	%rbx, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	movsd	(%r13,%rax,8), %xmm1

	/* Test A[p*n + k] != 0.0, treating NaN as nonzero. */
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm1
	jp	.Lpivot_nonzero
	je	.Lpivot_zero

.Lpivot_nonzero:
	cmpq	%r15, %rbx
	je	.Lno_swap

	/* r9 = &A[p*n] */
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r9

	/* Swap rows k and p. */
	xorl	%ecx, %ecx		/* j = 0 */
.Lswap_loop:
	cmpq	%r12, %rcx
	jge	.Lno_swap
	movsd	(%r8,%rcx,8), %xmm0
	movsd	(%r9,%rcx,8), %xmm2
	movsd	%xmm2, (%r8,%rcx,8)
	movsd	%xmm0, (%r9,%rcx,8)
	incq	%rcx
	jmp	.Lswap_loop

.Lno_swap:
	/* Divide entries below the pivot by A[k*n + k]. */
	movsd	(%r8,%r15,8), %xmm1
	leaq	1(%r15), %rcx		/* i = k + 1 */
.Ldivide_loop:
	cmpq	%r12, %rcx
	jge	.Lafter_pivot

	movq	%rcx, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	movsd	(%r13,%rax,8), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, (%r13,%rax,8)

	incq	%rcx
	jmp	.Ldivide_loop

.Lpivot_zero:
	testq	%rbp, %rbp
	jne	.Lafter_pivot
	leaq	1(%r15), %rbp		/* info = k + 1 */

.Lafter_pivot:
	/* Trailing submatrix update. */
	leaq	1(%r15), %rcx		/* i = k + 1 */
.Lupdate_i_loop:
	cmpq	%r12, %rcx
	jge	.Lnext_k

	/* r9 = &A[i*n], xmm2 = A[i*n + k] */
	movq	%rcx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r9
	movsd	(%r9,%r15,8), %xmm2

	leaq	1(%r15), %rdx		/* j = k + 1 */
.Lupdate_j_loop:
	cmpq	%r12, %rdx
	jge	.Lupdate_i_next

	movsd	(%r8,%rdx,8), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	(%r9,%rdx,8), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, (%r9,%rdx,8)

	incq	%rdx
	jmp	.Lupdate_j_loop

.Lupdate_i_next:
	incq	%rcx
	jmp	.Lupdate_i_loop

.Lnext_k:
	incq	%r15
	jmp	.Louter_loop

.Ldone:
	movq	%rbp, %rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	lu, .-lu

	.section	.rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
