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

	movq	%rdi, %r12		/* r12 = n */
	movq	%rsi, %r13		/* r13 = A */
	movq	%rdx, %r14		/* r14 = ipiv */
	movq	%r12, %r11
	salq	$3, %r11		/* r11 = row stride in bytes */
	xorl	%r15d, %r15d		/* info = 0 */
	xorl	%ebx, %ebx		/* k = 0 */

.Lcolumn_loop:
	/* Find the pivot in column k. */
	movq	%rbx, %rbp		/* p = k */
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rsi	/* &A[k][0] */

	movsd	(%rsi,%rbx,8), %xmm0
	andpd	.Labs_mask(%rip), %xmm0
	movapd	%xmm0, %xmm1		/* current largest magnitude */

	leaq	(%rsi,%rbx,8), %rsi
	addq	%r11, %rsi		/* &A[k+1][k] */
	leaq	1(%rbx), %rcx		/* i = k + 1 */

.Lpivot_loop:
	cmpq	%r12, %rcx
	jge	.Lpivot_done

	movsd	(%rsi), %xmm0
	andpd	.Labs_mask(%rip), %xmm0

	/* Update only on a strict improvement, preserving the smallest
	   row index when magnitudes are equal. */
	ucomisd	%xmm1, %xmm0
	jbe	.Lnot_greater
	movapd	%xmm0, %xmm1
	movq	%rcx, %rbp
.Lnot_greater:
	addq	%r11, %rsi
	incq	%rcx
	jmp	.Lpivot_loop

.Lpivot_done:
	movq	%rbp, (%r14,%rbx,8)	/* ipiv[k] = p */

	/* Test A[p][k] against zero. */
	movq	%rbp, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rdi	/* &A[p][0] */
	movsd	(%rdi,%rbx,8), %xmm0
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	jp	.Lpivot_nonzero		/* NaN != 0 */
	jne	.Lpivot_nonzero

	/* Zero pivot: record the first singular column. */
	testq	%r15, %r15
	jne	.Lafter_elimination
	leaq	1(%rbx), %r15
	jmp	.Lafter_elimination

.Lpivot_nonzero:
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rsi	/* &A[k][0] */

	cmpq	%rbp, %rbx
	je	.Lrows_swapped

	/* Swap all n columns of rows k and p, copying the bit patterns. */
	xorl	%ecx, %ecx
.Lswap_loop:
	movq	(%rsi,%rcx,8), %rax
	movq	(%rdi,%rcx,8), %rdx
	movq	%rdx, (%rsi,%rcx,8)
	movq	%rax, (%rdi,%rcx,8)
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lswap_loop

.Lrows_swapped:
	/* Divide entries below the pivot by A[k][k]. */
	movsd	(%rsi,%rbx,8), %xmm1
	leaq	(%rsi,%rbx,8), %rdx
	addq	%r11, %rdx		/* &A[k+1][k] */
	leaq	1(%rbx), %rcx

.Ldivide_loop:
	cmpq	%r12, %rcx
	jge	.Lafter_elimination
	movsd	(%rdx), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdx)
	addq	%r11, %rdx
	incq	%rcx
	jmp	.Ldivide_loop

.Lafter_elimination:
	/* Update the trailing submatrix. */
	leaq	1(%rbx), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jge	.Lnext_column

	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rsi	/* &A[k][0] */
	leaq	8(%rsi,%rbx,8), %rdi	/* &A[k][k+1] */
	leaq	(%rsi,%r11), %rdx	/* &A[k+1][0] */

.Lupdate_row_loop:
	movsd	(%rdx,%rbx,8), %xmm2	/* A[i][k] */
	leaq	8(%rdx,%rbx,8), %r8	/* &A[i][k+1] */
	movq	%rdi, %r9		/* &A[k][k+1] */
	leaq	1(%rbx), %r10		/* j = k + 1 */

.Lupdate_column_loop:
	cmpq	%r12, %r10
	jge	.Lupdate_row_done
	movsd	(%r9), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	(%r8), %xmm3
	subsd	%xmm0, %xmm3
	movsd	%xmm3, (%r8)
	addq	$8, %r8
	addq	$8, %r9
	incq	%r10
	jmp	.Lupdate_column_loop

.Lupdate_row_done:
	addq	%r11, %rdx
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lupdate_row_loop

.Lnext_column:
	incq	%rbx
	cmpq	%r12, %rbx
	jl	.Lcolumn_loop

	movq	%r15, %rax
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
