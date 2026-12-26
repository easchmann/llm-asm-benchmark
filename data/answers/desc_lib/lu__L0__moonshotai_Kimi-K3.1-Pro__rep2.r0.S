	.text
	.globl	lu
	.type	lu, @function
	.p2align 4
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
	movq	%r12, %rbp
	shlq	$3, %rbp		/* row stride in bytes */
	xorl	%r15d, %r15d		/* info = 0 */
	xorl	%ebx, %ebx		/* k = 0 */

.Louter_loop:
	/* r8 = &A[k*n], r9 = &A[k*n+k] */
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %r8
	leaq	(%r8,%rbx,8), %r9

	/* Pivot search. r10 = p, xmm0 = fabs(A[p*n+k]). */
	movq	%rbx, %r10
	movsd	(%r9), %xmm0
	andpd	.Labs_mask(%rip), %xmm0

	leaq	1(%rbx), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jge	.Lpivot_done

	leaq	(%r8,%rbp), %r11
	leaq	(%r11,%rbx,8), %rdx	/* &A[(k+1)*n+k] */

.Lpivot_loop:
	movsd	(%rdx), %xmm1
	andpd	.Labs_mask(%rip), %xmm1

	/* Skip the update unless candidate > current pivot, ordered. */
	ucomisd	%xmm0, %xmm1
	jbe	.Lpivot_next
	movq	%rcx, %r10
	movapd	%xmm1, %xmm0

.Lpivot_next:
	addq	%rbp, %rdx
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lpivot_loop

.Lpivot_done:
	movq	%r10, (%r14,%rbx,8)	/* ipiv[k] = p */

	/* r11 = &A[p*n] */
	movq	%r10, %rax
	imulq	%rbp, %rax
	leaq	(%r13,%rax), %r11

	/* Zero comparison must treat NaN as nonzero. */
	movsd	(%r11,%rbx,8), %xmm2
	xorpd	%xmm3, %xmm3
	ucomisd	%xmm3, %xmm2
	jp	.Lpivot_nonzero
	je	.Lsingular

.Lpivot_nonzero:
	cmpq	%rbx, %r10
	je	.Lno_swap

	/* Swap rows k and p. */
	movq	%r8, %rax
	movq	%r11, %rdx
	movq	%r12, %rcx
.Lswap_loop:
	movsd	(%rax), %xmm0
	movsd	(%rdx), %xmm1
	movsd	%xmm1, (%rax)
	movsd	%xmm0, (%rdx)
	addq	$8, %rax
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lswap_loop

.Lno_swap:
	/* Divide the entries below the pivot by the new A[k,k]. */
	leaq	1(%rbx), %rcx
	cmpq	%r12, %rcx
	jge	.Lupdate

	movsd	(%r9), %xmm5		/* denominator */
	leaq	(%r8,%rbp), %rax
	leaq	(%rax,%rbx,8), %rax	/* &A[(k+1)*n+k] */

.Ldivide_loop:
	movsd	(%rax), %xmm0
	divsd	%xmm5, %xmm0
	movsd	%xmm0, (%rax)
	addq	%rbp, %rax
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Ldivide_loop
	jmp	.Lupdate

.Lsingular:
	testq	%r15, %r15
	jne	.Lupdate
	leaq	1(%rbx), %r15		/* info = k + 1 */

.Lupdate:
	/* Update A[i,j] for i,j > k. */
	leaq	1(%rbx), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jge	.Louter_next

	leaq	(%r8,%rbp), %rax	/* current row i */
	leaq	8(%r9), %r9		/* &A[k*n+k+1] */

	movq	%r12, %rsi
	subq	%rbx, %rsi
	decq	%rsi			/* number of trailing columns */

.Lupdate_row:
	vbroadcastsd (%rax,%rbx,8), %ymm4	/* A[i,k] */
	leaq	8(%rax,%rbx,8), %rdx	/* &A[i,k+1] */
	movq	%r9, %r11		/* &A[k,k+1] */
	movq	%rsi, %rdi		/* columns remaining */

	cmpq	$4, %rdi
	jb	.Lupdate_tail_test

.Lupdate_vector:
	vmovupd	(%r11), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vmovupd	(%rdx), %ymm0
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %r11
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lupdate_vector

.Lupdate_tail_test:
	testq	%rdi, %rdi
	jz	.Lupdate_next_row

.Lupdate_tail:
	vmovsd	(%r11), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vmovsd	(%rdx), %xmm0
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %r11
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lupdate_tail

.Lupdate_next_row:
	addq	%rbp, %rax
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lupdate_row

	vzeroupper

.Louter_next:
	incq	%rbx
	cmpq	%r12, %rbx
	jl	.Louter_loop

	movq	%r15, %rax
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	lu, .-lu

	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
