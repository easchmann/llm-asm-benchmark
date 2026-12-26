	.text
	.p2align 4
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	%rdx, %r14		/* ipiv */
	leaq	(, %r12, 8), %r11	/* row stride in bytes */

	xorl	%r15d, %r15d		/* k = 0 */
	xorl	%ebx, %ebx		/* info = 0 */

.Lcolumn_loop:
	/* r10 = address of row k, r8 = address of A[k][k]. */
	movq	%r15, %rax
	imulq	%r11, %rax
	leaq	(%r13, %rax), %r10
	leaq	(%r10, %r15, 8), %r8

	/* Find the first row having the largest absolute value in column k. */
	movsd	(%r8), %xmm0
	andpd	.Labs_mask(%rip), %xmm0
	movq	%r15, %r9		/* p = k */

	leaq	1(%r15), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jge	.Lpivot_found
	leaq	(%r8, %r11), %rdi	/* &A[k+1][k] */

.Lpivot_search:
	movsd	(%rdi), %xmm1
	andpd	.Labs_mask(%rip), %xmm1

	/* A strict increase is required, so ties retain the smallest index. */
	ucomisd	%xmm0, %xmm1
	jbe	.Lpivot_next
	movapd	%xmm1, %xmm0
	movq	%rcx, %r9

.Lpivot_next:
	addq	%r11, %rdi
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lpivot_search

.Lpivot_found:
	movq	%r9, (%r14, %r15, 8)	/* ipiv[k] = p */

	/* Form the address of row p and load A[p][k] before swapping. */
	movq	%r9, %rax
	imulq	%r11, %rax
	leaq	(%r13, %rax), %rsi
	movsd	(%rsi, %r15, 8), %xmm2

	/* Test A[p][k] != 0.  NaNs take the nonzero path. */
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm2
	jp	.Lpivot_nonzero
	je	.Lsingular

.Lpivot_nonzero:
	/* Swap complete rows k and p. */
	cmpq	%r15, %r9
	je	.Lrows_swapped
	xorl	%edx, %edx		/* j = 0 */

.Lswap_loop:
	movq	(%r10, %rdx, 8), %rax
	movq	(%rsi, %rdx, 8), %rcx
	movq	%rcx, (%r10, %rdx, 8)
	movq	%rax, (%rsi, %rdx, 8)
	incq	%rdx
	cmpq	%r12, %rdx
	jl	.Lswap_loop

.Lrows_swapped:
	/* Divide entries below the pivot by the saved pivot value. */
	leaq	1(%r15), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jge	.Ltrailing_update
	leaq	(%r8, %r11), %rdi	/* &A[k+1][k] */

.Ldivide_loop:
	movsd	(%rdi), %xmm0
	divsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi)
	addq	%r11, %rdi
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Ldivide_loop
	jmp	.Ltrailing_update

.Lsingular:
	testq	%rbx, %rbx
	jne	.Ltrailing_update
	leaq	1(%r15), %rbx		/* info = k + 1 */

.Ltrailing_update:
	/* Update rows and columns k+1 through n-1. */
	leaq	1(%r15), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jge	.Lnext_column
	leaq	(%r10, %r11), %rsi	/* address of row k+1 */

.Lupdate_row_loop:
	movsd	(%rsi, %r15, 8), %xmm3	/* A[i][k] */

	leaq	1(%r15), %rdx		/* j = k + 1 */
	leaq	(%r10, %rdx, 8), %rdi	/* &A[k][j] */
	leaq	(%rsi, %rdx, 8), %r8	/* &A[i][j] */

.Lupdate_column_loop:
	movsd	(%r8), %xmm0
	movsd	(%rdi), %xmm1
	mulsd	%xmm3, %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%r8)

	addq	$8, %r8
	addq	$8, %rdi
	incq	%rdx
	cmpq	%r12, %rdx
	jl	.Lupdate_column_loop

	addq	%r11, %rsi		/* next row i */
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lupdate_row_loop

.Lnext_column:
	incq	%r15
	cmpq	%r12, %r15
	jl	.Lcolumn_loop

	movq	%rbx, %rax		/* return info */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	lu, .-lu

	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
