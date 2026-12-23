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
	xorl	%ebx, %ebx		/* info = 0 */
	xorl	%r15d, %r15d		/* k = 0 */

	testq	%r12, %r12
	jle	.Ldone

.Louter_loop:
	movq	%r15, %rbp		/* p = k */

	/* r10 = &A[k*n + k], and xmm1 = fabs(that element). */
	movq	%r15, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	leaq	(%r13,%rax,8), %r10
	movsd	(%r10), %xmm1
	andpd	.Labs_mask(%rip), %xmm1

	/* Find the pivot row. */
	leaq	1(%r15), %rcx		/* i = k + 1 */
.Lpivot_loop:
	cmpq	%r12, %rcx
	jge	.Lpivot_done

	movq	%rcx, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	movsd	(%r13,%rax,8), %xmm3
	andpd	.Labs_mask(%rip), %xmm3

	/* Skip unless candidate absolute value is strictly greater.
	   This also skips the comparison when either operand is NaN. */
	ucomisd	%xmm1, %xmm3
	jbe	.Lpivot_next
	movq	%rcx, %rbp
	movapd	%xmm3, %xmm1

.Lpivot_next:
	incq	%rcx
	jmp	.Lpivot_loop

.Lpivot_done:
	movq	%rbp, (%r14,%r15,8)	/* ipiv[k] = p */

	/* xmm0 = A[p*n + k], before any row interchange. */
	movq	%rbp, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	leaq	(%r13,%rax,8), %r11
	movsd	(%r11), %xmm0

	/* Test A[p*n + k] != 0.0.  Unordered (NaN) counts as nonzero. */
	xorpd	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm0
	jp	.Lpivot_nonzero
	jne	.Lpivot_nonzero

	/* Zero pivot: record only the first such pivot. */
	testq	%rbx, %rbx
	jne	.Lupdate
	leaq	1(%r15), %rbx
	jmp	.Lupdate

.Lpivot_nonzero:
	cmpq	%r15, %rbp
	je	.Ldivide_setup

	/* Interchange rows k and p. */
	movq	%r15, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r8	/* row k */
	movq	%rbp, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r9	/* row p */

	xorl	%ecx, %ecx		/* j = 0 */
.Lswap_loop:
	cmpq	%r12, %rcx
	jge	.Ldivide_setup
	movsd	(%r8,%rcx,8), %xmm1
	movsd	(%r9,%rcx,8), %xmm2
	movsd	%xmm2, (%r8,%rcx,8)
	movsd	%xmm1, (%r9,%rcx,8)
	incq	%rcx
	jmp	.Lswap_loop

.Ldivide_setup:
	/* The selected pivot value is now A[k*n + k]. */
	movapd	%xmm0, %xmm5
	leaq	1(%r15), %rcx		/* i = k + 1 */

.Ldivide_loop:
	cmpq	%r12, %rcx
	jge	.Lupdate

	movq	%rcx, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	movsd	(%r13,%rax,8), %xmm1
	divsd	%xmm5, %xmm1
	movsd	%xmm1, (%r13,%rax,8)

	incq	%rcx
	jmp	.Ldivide_loop

.Lupdate:
	/* r9 = base address of row k. */
	movq	%r15, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r9

	leaq	1(%r15), %rcx		/* i = k + 1 */
.Lupdate_i_loop:
	cmpq	%r12, %rcx
	jge	.Louter_next

	/* r8 = base address of row i; xmm6 = A[i*n + k]. */
	movq	%rcx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r8
	movsd	(%r8,%r15,8), %xmm6

	leaq	1(%r15), %rdx		/* j = k + 1 */
.Lupdate_j_loop:
	cmpq	%r12, %rdx
	jge	.Lupdate_next_i

	movsd	(%r9,%rdx,8), %xmm7
	mulsd	%xmm6, %xmm7
	movsd	(%r8,%rdx,8), %xmm1
	subsd	%xmm7, %xmm1
	movsd	%xmm1, (%r8,%rdx,8)

	incq	%rdx
	jmp	.Lupdate_j_loop

.Lupdate_next_i:
	incq	%rcx
	jmp	.Lupdate_i_loop

.Louter_next:
	incq	%r15
	cmpq	%r12, %r15
	jl	.Louter_loop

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
