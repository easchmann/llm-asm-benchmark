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
	xorl	%ebx, %ebx		/* return value: first zero pivot + 1, or 0 */
	xorl	%r15d, %r15d		/* k */

	movq	%r12, %rbp
	shlq	$3, %rbp		/* row stride in bytes */

	movabsq	$0x7fffffffffffffff, %rax
	vmovq	%rax, %xmm7		/* absolute-value mask */

.Louter:
	/* r10 = &A[k,0], r11 = &A[k,k] */
	movq	%r15, %rax
	imulq	%rbp, %rax
	leaq	(%r13,%rax), %r10
	leaq	(%r10,%r15,8), %r11

	/* Find the first row attaining the maximum absolute pivot. */
	vmovsd	(%r11), %xmm0
	vandpd	%xmm7, %xmm0, %xmm0	/* maximum absolute value so far */
	movq	%r15, %r8		/* pivot row */
	leaq	1(%r15), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jae	.Lpivot_found

	leaq	(%r11,%rbp), %rsi	/* &A[i,k] */
.Lpivot_search:
	vmovsd	(%rsi), %xmm1
	vandpd	%xmm7, %xmm1, %xmm1
	vucomisd %xmm0, %xmm1		/* candidate versus current maximum */
	jbe	.Lpivot_next		/* strict improvement only: preserves ties */
	vmovapd	%xmm1, %xmm0
	movq	%rcx, %r8
.Lpivot_next:
	addq	%rbp, %rsi
	incq	%rcx
	cmpq	%r12, %rcx
	jb	.Lpivot_search

.Lpivot_found:
	movq	%r8, (%r14,%r15,8)	/* ipiv[k] = pivot row */

	/* Interchange complete rows, including previously computed L columns. */
	cmpq	%r15, %r8
	je	.Lafter_swap
	movq	%r8, %rax
	imulq	%rbp, %rax
	leaq	(%r13,%rax), %rsi	/* &A[ipiv[k],0] */
	xorl	%edx, %edx		/* j */
.Lswap_loop:
	movq	(%r10,%rdx,8), %rax
	movq	(%rsi,%rdx,8), %rcx
	movq	%rcx, (%r10,%rdx,8)
	movq	%rax, (%rsi,%rdx,8)
	incq	%rdx
	cmpq	%r12, %rdx
	jb	.Lswap_loop

.Lafter_swap:
	vmovsd	(%r11), %xmm0		/* pivot after the interchange */
	vxorpd	%xmm2, %xmm2, %xmm2
	vucomisd %xmm2, %xmm0
	jp	.Lnonzero_pivot		/* NaNs, if supplied, are not zero pivots */
	je	.Lzero_pivot

.Lnonzero_pivot:
	leaq	1(%r15), %rcx		/* i = k + 1 */
	cmpq	%r12, %rcx
	jae	.Lnext_outer

	vmovapd	%xmm0, %xmm6		/* save divisor */
	movq	%r12, %r9
	subq	%rcx, %r9		/* number of trailing columns, n-k-1 */
	leaq	8(%r11), %rdi		/* &A[k,k+1] */
	leaq	(%r11,%rbp), %rsi	/* &A[k+1,k] */

.Lelimination_row:
	vmovsd	(%rsi), %xmm1
	vdivsd	%xmm6, %xmm1, %xmm1	/* multiplier */
	vmovsd	%xmm1, (%rsi)		/* store L[i,k] */

	movq	%r9, %r8		/* elements still to update */
	leaq	8(%rsi), %rdx		/* &A[i,k+1] */
	movq	%rdi, %rax		/* &A[k,k+1] */

	cmpq	$4, %r8
	jb	.Lscalar_check
	vbroadcastsd %xmm1, %ymm1

.Lupdate_vector:
	vmovupd	(%rax), %ymm2
	vmovupd	(%rdx), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdx)
	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lupdate_vector

.Lscalar_check:
	testq	%r8, %r8
	jz	.Lrow_done
.Lupdate_scalar:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rdx), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx)
	addq	$8, %rax
	addq	$8, %rdx
	decq	%r8
	jnz	.Lupdate_scalar

.Lrow_done:
	addq	%rbp, %rsi		/* next row, same column k */
	incq	%rcx
	cmpq	%r12, %rcx
	jb	.Lelimination_row
	jmp	.Lnext_outer

.Lzero_pivot:
	/* No division or trailing update; record only the first zero pivot. */
	testq	%rbx, %rbx
	jnz	.Lnext_outer
	leaq	1(%r15), %rbx

.Lnext_outer:
	incq	%r15
	cmpq	%r12, %r15
	jb	.Louter

	movq	%rbx, %rax
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	lu, .-lu

	.section	.note.GNU-stack,"",@progbits
