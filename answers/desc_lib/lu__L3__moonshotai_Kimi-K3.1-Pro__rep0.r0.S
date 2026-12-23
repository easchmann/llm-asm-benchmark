	.section .rodata
	.p2align 4
.Llu_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.text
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
	movq	%r12, %r15
	shlq	$3, %r15		/* row stride in bytes */

	xorl	%ebx, %ebx		/* k = 0 */
	xorl	%ebp, %ebp		/* return value / first singular column */

.Lcolumn_loop:
	/* r8 = address of row k */
	movq	%rbx, %rax
	imulq	%r15, %rax
	leaq	(%r13,%rax), %r8

	/* Find the first row having the largest absolute entry in column k. */
	movsd	(%r8,%rbx,8), %xmm0
	andpd	.Llu_abs_mask(%rip), %xmm0	/* current maximum */
	movq	%rbx, %r9			/* p = k */

	leaq	1(%rbx), %r11			/* i = k + 1 */
	cmpq	%r12, %r11
	jae	.Lpivot_search_done
	leaq	(%r8,%r15), %r10		/* row i */

.Lpivot_search_loop:
	movsd	(%r10,%rbx,8), %xmm1
	andpd	.Llu_abs_mask(%rip), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lpivot_not_larger		/* also handles unordered */
	movapd	%xmm1, %xmm0
	movq	%r11, %r9

.Lpivot_not_larger:
	addq	%r15, %r10
	incq	%r11
	cmpq	%r12, %r11
	jb	.Lpivot_search_loop

.Lpivot_search_done:
	movq	%r9, (%r14,%rbx,8)		/* ipiv[k] = p */

	/* A singular column is left entirely unchanged. */
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	jp	.Lhave_pivot			/* NaN is not zero */
	je	.Lsingular_column
	jmp	.Lhave_pivot

.Lsingular_column:
	testq	%rbp, %rbp
	jne	.Lnext_column
	leaq	1(%rbx), %rbp
	jmp	.Lnext_column

.Lhave_pivot:
	/* Swap rows k and p, including columns before and after k. */
	cmpq	%rbx, %r9
	je	.Lrows_ready

	movq	%r9, %rax
	imulq	%r15, %rax
	leaq	(%r13,%rax), %r10		/* row p */
	xorl	%ecx, %ecx			/* j = 0 */

.Lswap_loop:
	movsd	(%r8,%rcx,8), %xmm0
	movsd	(%r10,%rcx,8), %xmm1
	movsd	%xmm1, (%r8,%rcx,8)
	movsd	%xmm0, (%r10,%rcx,8)
	incq	%rcx
	cmpq	%r12, %rcx
	jb	.Lswap_loop

.Lrows_ready:
	movsd	(%r8,%rbx,8), %xmm3		/* diagonal pivot */

	leaq	1(%rbx), %r11			/* i = k + 1 */
	cmpq	%r12, %r11
	jae	.Lnext_column
	leaq	(%r8,%r15), %r10		/* row i */

.Lelimination_row_loop:
	/* Form and store L(i,k). */
	movsd	(%r10,%rbx,8), %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, (%r10,%rbx,8)

	/* Duplicate the multiplier for two-wide updates. */
	unpcklpd	%xmm0, %xmm0
	leaq	1(%rbx), %rcx			/* j = k + 1 */

.Lelimination_column_loop:
	/* Process two columns when both are inside the row. */
	leaq	1(%rcx), %rax
	cmpq	%r12, %rax
	jae	.Lelimination_tail

	movupd	(%r8,%rcx,8), %xmm1
	mulpd	%xmm0, %xmm1
	movupd	(%r10,%rcx,8), %xmm2
	subpd	%xmm1, %xmm2
	movupd	%xmm2, (%r10,%rcx,8)
	addq	$2, %rcx
	jmp	.Lelimination_column_loop

.Lelimination_tail:
	cmpq	%r12, %rcx
	jae	.Lelimination_row_done

	movsd	(%r8,%rcx,8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%r10,%rcx,8), %xmm2
	subsd	%xmm1, %xmm2
	movsd	%xmm2, (%r10,%rcx,8)

.Lelimination_row_done:
	addq	%r15, %r10
	incq	%r11
	cmpq	%r12, %r11
	jb	.Lelimination_row_loop

.Lnext_column:
	incq	%rbx
	cmpq	%r12, %rbx
	jb	.Lcolumn_loop

	movq	%rbp, %rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	lu, .-lu

	.section .note.GNU-stack,"",@progbits
