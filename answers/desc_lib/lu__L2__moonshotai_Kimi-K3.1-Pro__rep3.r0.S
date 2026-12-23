	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	%rdx, %r14		/* ipiv */
	xorl	%ebx, %ebx		/* return value: first zero pivot, or 0 */
	xorl	%r15d, %r15d		/* k */

	movabsq	$0x7fffffffffffffff, %rax
	vmovq	%rax, %xmm15		/* absolute-value mask */

.Lk_loop:
	cmpq	%r12, %r15
	jge	.Ldone

	/* rbp = &A[k*n] */
	movq	%r15, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rbp

	/* Find the first maximizer of abs(A[i*n+k]), i >= k. */
	leaq	(%rbp,%r15,8), %rsi
	vmovq	(%rsi), %xmm0
	vandpd	%xmm15, %xmm0, %xmm1	/* largest absolute value so far */
	movq	%r15, %r8		/* pivot row */
	leaq	1(%r15), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jge	.Lpivot_found

	movq	%r12, %r9
	shlq	$3, %r9			/* row stride in bytes */
	leaq	(%rsi,%r9), %rdi

.Lpivot_loop:
	vmovq	(%rdi), %xmm2
	vandpd	%xmm15, %xmm2, %xmm2
	vucomisd	%xmm1, %xmm2
	jbe	.Lnot_better		/* strict improvement preserves first tie */
	vmovapd	%xmm2, %xmm1
	movq	%rcx, %r8
.Lnot_better:
	addq	%r9, %rdi
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lpivot_loop

.Lpivot_found:
	movq	%r8, (%r14,%r15,8)

	/* Interchange complete rows k and ipiv[k]. */
	cmpq	%r15, %r8
	je	.Lafter_swap

	movq	%r8, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rdi	/* pivot row address */
	xorl	%ecx, %ecx		/* column index */
	movq	%r12, %rax		/* elements remaining */

.Lswap_four:
	cmpq	$4, %rax
	jl	.Lswap_tail
	vmovupd	(%rbp,%rcx,8), %ymm0
	vmovupd	(%rdi,%rcx,8), %ymm1
	vmovupd	%ymm1, (%rbp,%rcx,8)
	vmovupd	%ymm0, (%rdi,%rcx,8)
	addq	$4, %rcx
	subq	$4, %rax
	jmp	.Lswap_four

.Lswap_tail:
	testq	%rax, %rax
	jz	.Lafter_swap
	vmovq	(%rbp,%rcx,8), %xmm0
	vmovq	(%rdi,%rcx,8), %xmm1
	vmovq	%xmm1, (%rbp,%rcx,8)
	vmovq	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	decq	%rax
	jmp	.Lswap_tail

.Lafter_swap:
	/* Test the selected pivot for positive or negative zero. */
	vmovq	(%rbp,%r15,8), %xmm0
	vxorpd	%xmm2, %xmm2, %xmm2
	vucomisd	%xmm2, %xmm0
	jp	.Lnonzero_pivot
	je	.Lzero_pivot

.Lnonzero_pivot:
	leaq	1(%r15), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jge	.Lnext_k

	movq	%r12, %r9
	shlq	$3, %r9
	leaq	(%rbp,%r9), %rsi	/* address of row i */
	leaq	1(%r15), %r8		/* first trailing column */

.Lrow_loop:
	/* Form and store the multiplier L[i,k]. */
	vmovq	(%rsi,%r15,8), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%r15,8)

	movq	%r12, %rax
	subq	%r8, %rax		/* number of trailing columns */
	jz	.Lrow_done

	leaq	(%rsi,%r8,8), %rdi	/* destination row, trailing part */
	leaq	(%rbp,%r8,8), %rdx	/* pivot row, trailing part */
	vbroadcastsd	(%rsi,%r15,8), %ymm1

.Lupdate_four:
	cmpq	$4, %rax
	jl	.Lupdate_two_test
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rdi), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi)
	addq	$32, %rdx
	addq	$32, %rdi
	subq	$4, %rax
	jmp	.Lupdate_four

.Lupdate_two_test:
	cmpq	$2, %rax
	jl	.Lupdate_one_test
	vmovupd	(%rdx), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm2
	vmovupd	(%rdi), %xmm3
	vsubpd	%xmm2, %xmm3, %xmm3
	vmovupd	%xmm3, (%rdi)
	addq	$16, %rdx
	addq	$16, %rdi
	subq	$2, %rax

.Lupdate_one_test:
	testq	%rax, %rax
	jz	.Lrow_done
	vmovq	(%rdx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovq	(%rdi), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi)

.Lrow_done:
	addq	%r9, %rsi
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lrow_loop
	jmp	.Lnext_k

.Lzero_pivot:
	testq	%rbx, %rbx
	jnz	.Lnext_k
	leaq	1(%r15), %rbx

.Lnext_k:
	incq	%r15
	jmp	.Lk_loop

.Ldone:
	vzeroupper
	movq	%rbx, %rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lu, .-lu

	.section	.note.GNU-stack,"",@progbits
