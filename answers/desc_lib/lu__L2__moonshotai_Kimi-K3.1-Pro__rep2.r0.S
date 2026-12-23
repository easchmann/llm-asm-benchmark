	.section .rodata
	.p2align 4
.Labs_mask:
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
	xorl	%ebx, %ebx		/* return value / first zero pivot */
	xorl	%r15d, %r15d		/* k */
	movq	%r13, %rbp		/* &A[k*n+k] */
	movq	%r12, %r11
	salq	$3, %r11		/* row stride in bytes */

.Louter_loop:
	cmpq	%r12, %r15
	jge	.Ldone

	/* Find the first row attaining the maximum absolute column value. */
	movsd	(%rbp), %xmm0
	andpd	.Labs_mask(%rip), %xmm0
	movapd	%xmm0, %xmm1		/* current maximum */
	movq	%r15, %r10		/* pivot row */

	leaq	1(%r15), %r9		/* i = k + 1 */
	cmpq	%r12, %r9
	jge	.Lpivot_found
	leaq	(%rbp,%r11), %r8	/* &A[i*n+k] */

.Lpivot_loop:
	movsd	(%r8), %xmm0
	andpd	.Labs_mask(%rip), %xmm0
	ucomisd	%xmm1, %xmm0
	jbe	.Lpivot_next		/* also handles unordered as no update */
	movapd	%xmm0, %xmm1
	movq	%r9, %r10

.Lpivot_next:
	addq	%r11, %r8
	incq	%r9
	cmpq	%r12, %r9
	jl	.Lpivot_loop

.Lpivot_found:
	movq	%r10, (%r14,%r15,8)	/* ipiv[k] */

	/* Interchange complete rows k and ipiv[k], if necessary. */
	cmpq	%r15, %r10
	je	.Lafter_swap

	movq	%rbp, %r8
	movq	%r15, %rax
	salq	$3, %rax
	subq	%rax, %r8		/* row k base: &A[k*n] */

	movq	%r10, %rax
	subq	%r15, %rax
	imulq	%r11, %rax
	leaq	(%r8,%rax), %r9		/* pivot row base */

	movq	%r12, %rcx
.Lswap_loop:
	movsd	(%r8), %xmm0
	movsd	(%r9), %xmm1
	movsd	%xmm1, (%r8)
	movsd	%xmm0, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jne	.Lswap_loop

.Lafter_swap:
	/* Shifting left by one makes both +0 and -0 compare as zero. */
	movq	(%rbp), %rax
	shlq	$1, %rax
	testq	%rax, %rax
	jz	.Lzero_pivot

	/* m = n-k-1.  There is nothing else to do when m == 0. */
	movq	%r12, %rcx
	subq	%r15, %rcx
	decq	%rcx
	testq	%rcx, %rcx
	jz	.Lstep_done

	/* Divide the entries below the pivot by the pivot. */
	movsd	(%rbp), %xmm7
	leaq	(%rbp,%r11), %r8
	movq	%rcx, %r9

.Ldivide_loop:
	movsd	(%r8), %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, (%r8)
	addq	%r11, %r8
	decq	%r9
	jne	.Ldivide_loop

	/* Rank-one update of the trailing submatrix. */
	leaq	(%rbp,%r11), %r8	/* &A[i*n+k], initially i=k+1 */
	movq	%rcx, %r9		/* number of rows to update */

.Lupdate_row:
	movsd	(%r8), %xmm6		/* L[i,k] */
	movapd	%xmm6, %xmm5
	unpcklpd %xmm5, %xmm5		/* duplicate L[i,k] in both lanes */

	leaq	8(%rbp), %rax		/* &A[k*n+k+1] */
	leaq	8(%r8), %r10		/* &A[i*n+k+1] */
	movq	%rcx, %rdx		/* remaining columns */

	cmpq	$2, %rdx
	jb	.Lupdate_tail

.Lupdate_pair:
	movupd	(%rax), %xmm0
	mulpd	%xmm5, %xmm0
	movupd	(%r10), %xmm1
	subpd	%xmm0, %xmm1
	movupd	%xmm1, (%r10)
	addq	$16, %rax
	addq	$16, %r10
	subq	$2, %rdx
	cmpq	$2, %rdx
	jae	.Lupdate_pair

.Lupdate_tail:
	testq	%rdx, %rdx
	jz	.Lupdate_row_done
	movsd	(%rax), %xmm0
	mulsd	%xmm6, %xmm0
	movsd	(%r10), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, (%r10)

.Lupdate_row_done:
	addq	%r11, %r8
	decq	%r9
	jne	.Lupdate_row
	jmp	.Lstep_done

.Lzero_pivot:
	testq	%rbx, %rbx
	jne	.Lstep_done
	leaq	1(%r15), %rbx		/* record k+1, but continue factoring */

.Lstep_done:
	incq	%r15
	leaq	8(%rbp,%r11), %rbp	/* next diagonal element */
	jmp	.Louter_loop

.Ldone:
	movq	%rbx, %rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	lu, .-lu

	.section .note.GNU-stack,"",@progbits
