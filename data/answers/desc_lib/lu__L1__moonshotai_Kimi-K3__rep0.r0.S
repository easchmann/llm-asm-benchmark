	.text
	.p2align 4
	.globl lu
	.type lu, @function
lu:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	%rdx, %r14		/* ipiv */
	xorl	%ebx, %ebx		/* info = 0 */

	movq	%r12, %r9
	shlq	$3, %r9			/* row size in bytes */
	movq	%r13, %r11		/* &A[k][k] */
	xorl	%r15d, %r15d		/* k = 0 */

	/* xmm7 = abs mask 0x7fffffffffffffff in each qword */
	vpcmpeqd %xmm7, %xmm7, %xmm7
	vpsrlq	$1, %xmm7, %xmm7

.Llu_outer:
	cmpq	%r12, %r15
	jge	.Llu_done

	/* Find the first maximizer of |A[i][k]| among i >= k. */
	vmovsd	(%r11), %xmm0
	vandpd	%xmm7, %xmm0, %xmm0
	movq	%r15, %r8		/* p = k */
	leaq	1(%r15), %rcx		/* i = k + 1 */
	leaq	(%r11,%r9), %rax	/* &A[i][k] */

.Llu_pivot_scan:
	cmpq	%r12, %rcx
	jge	.Llu_pivot_done

	vmovsd	(%rax), %xmm1
	vandpd	%xmm7, %xmm1, %xmm1
	vucomisd %xmm0, %xmm1		/* candidate > best ? */
	ja	.Llu_new_pivot

.Llu_pivot_advance:
	addq	%r9, %rax
	incq	%rcx
	jmp	.Llu_pivot_scan

.Llu_new_pivot:
	vmovapd	%xmm1, %xmm0
	movq	%rcx, %r8
	jmp	.Llu_pivot_advance

.Llu_pivot_done:
	movq	%r8, (%r14,%r15,8)	/* ipiv[k] = p */

	/* Load A[p][k].  rax becomes the base of row p. */
	movq	%r8, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rax
	vmovsd	(%rax,%r15,8), %xmm2

	vxorpd	%xmm3, %xmm3, %xmm3
	vucomisd %xmm3, %xmm2
	jp	.Llu_pivot_nonzero	/* NaN is != 0 */
	jne	.Llu_pivot_nonzero

	/* Singular pivot: retain first such k in info. */
	testq	%rbx, %rbx
	jne	.Llu_no_new_info
	leaq	1(%r15), %rbx
.Llu_no_new_info:
	jmp	.Llu_trailing_update

.Llu_pivot_nonzero:
	/* Exchange complete rows k and p. */
	cmpq	%r15, %r8
	je	.Llu_scale_column

	movq	%r15, %r10
	shlq	$3, %r10			/* k*sizeof(double) */
	movq	%r11, %rdx
	subq	%r10, %rdx			/* base of row k */
						/* rax is already row p base */
	movq	%r12, %rcx

.Llu_swap_vector:
	cmpq	$4, %rcx
	jb	.Llu_swap_tail_test
	vmovupd	(%rdx), %ymm0
	vmovupd	(%rax), %ymm1
	vmovupd	%ymm1, (%rdx)
	vmovupd	%ymm0, (%rax)
	addq	$32, %rdx
	addq	$32, %rax
	subq	$4, %rcx
	jmp	.Llu_swap_vector

.Llu_swap_tail_test:
	testq	%rcx, %rcx
	jz	.Llu_scale_column
.Llu_swap_tail:
	movq	(%rdx), %r10
	movq	(%rax), %rdi
	movq	%rdi, (%rdx)
	movq	%r10, (%rax)
	addq	$8, %rdx
	addq	$8, %rax
	decq	%rcx
	jne	.Llu_swap_tail

.Llu_scale_column:
	/* A[i][k] /= A[k][k] for i > k. */
	vmovsd	(%r11), %xmm2
	leaq	1(%r15), %rcx
	leaq	(%r11,%r9), %rax

.Llu_scale_loop:
	cmpq	%r12, %rcx
	jge	.Llu_trailing_update
	vmovsd	(%rax), %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	%r9, %rax
	incq	%rcx
	jmp	.Llu_scale_loop

.Llu_trailing_update:
	/* For i > k and j > k:
	     A[i][j] -= A[i][k] * A[k][j]. */
	leaq	1(%r15), %rcx
	leaq	(%r11,%r9), %r8		/* &A[i][k] */

.Llu_update_row:
	cmpq	%r12, %rcx
	jge	.Llu_next_outer

	vmovsd	(%r8), %xmm2
	vbroadcastsd %xmm2, %ymm2		/* A[i][k] */

	leaq	8(%r11), %r10			/* &A[k][k+1] */
	leaq	8(%r8), %rdx			/* &A[i][k+1] */

	movq	%r12, %rdi
	subq	%r15, %rdi
	subq	$1, %rdi			/* number of j values */

.Llu_update_vector:
	cmpq	$4, %rdi
	jb	.Llu_update_tail_test
	vmovupd	(%r10), %ymm1			/* A[k][j] */
	vmovupd	(%rdx), %ymm3			/* A[i][j] */
	vmulpd	%ymm1, %ymm2, %ymm0
	vsubpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdx)
	addq	$32, %r10
	addq	$32, %rdx
	subq	$4, %rdi
	jmp	.Llu_update_vector

.Llu_update_tail_test:
	testq	%rdi, %rdi
	jz	.Llu_next_update_row
.Llu_update_tail:
	vmovapd	%xmm2, %xmm3
	vmulsd	(%r10), %xmm3, %xmm3
	vmovsd	(%rdx), %xmm1
	vsubsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	addq	$8, %r10
	addq	$8, %rdx
	decq	%rdi
	jne	.Llu_update_tail

.Llu_next_update_row:
	addq	%r9, %r8
	incq	%rcx
	jmp	.Llu_update_row

.Llu_next_outer:
	addq	%r9, %r11
	addq	$8, %r11			/* next diagonal */
	incq	%r15
	jmp	.Llu_outer

.Llu_done:
	movq	%rbx, %rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	retq
	.size lu, .-lu

	.section .note.GNU-stack,"",@progbits
