	.text
	.globl	trmm
	.type	trmm, @function

/*
 * B := alpha * A^T * B
 *
 * A^T is unit upper triangular, so row i of the result is
 *
 *   alpha * (B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:]).
 *
 * Rows are processed in increasing i order.  Thus, when row i is
 * overwritten, none of the rows needed by later iterations has changed.
 *
 * Arguments:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Make four copies of alpha in ymm15. */
	subq	$8, %rsp
	vmovsd	%xmm0, (%rsp)
	vbroadcastsd	(%rsp), %ymm15
	addq	$8, %rsp

	movq	%rdi, %r14		/* r14 = m */
	movq	%rsi, %r13		/* r13 = n */
	movq	%rdx, %r12		/* r12 = A */
	movq	%rcx, %r15		/* r15 = B */

	movq	%rdi, %r8
	shlq	$3, %r8			/* r8  = m*sizeof(double), A row stride */
	movq	%rsi, %r9
	shlq	$3, %r9			/* r9  = n*sizeof(double), B row stride */

	xorl	%ebx, %ebx		/* i = 0 */
	movq	%r15, %rbp		/* rbp = &B[0,0] */

	/* For i=0, the first coefficient is A[1,0] = A[m]. */
	leaq	(%r12,%r8), %r10

.Louter_i:
	/* r11 = m-i-1, the number of rows below row i. */
	movq	%r14, %r11
	subq	%rbx, %r11
	decq	%r11
	testq	%r11, %r11
	jz	.Lscale_row

	movq	%r10, %rsi		/* rsi = &A[i+1,i] */
	leaq	(%rbp,%r9), %rdx	/* rdx = &B[i+1,0] */
	movq	%r11, %rdi		/* k loop counter */

.Lnext_k:
	vbroadcastsd	(%rsi), %ymm8	/* A[k,i] */

	xorl	%eax, %eax		/* byte offset within the rows */
	movq	%r9, %rcx		/* bytes remaining */

	/* B[i,j:j+16] += A[k,i] * B[k,j:j+16], four vectors at a time. */
.Lupdate_16:
	cmpq	$128, %rcx
	jb	.Lupdate_4

	vmovupd	0(%rbp,%rax), %ymm4
	vmovupd	0(%rdx,%rax), %ymm5
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, 0(%rbp,%rax)

	vmovupd	32(%rbp,%rax), %ymm4
	vmovupd	32(%rdx,%rax), %ymm5
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, 32(%rbp,%rax)

	vmovupd	64(%rbp,%rax), %ymm4
	vmovupd	64(%rdx,%rax), %ymm5
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, 64(%rbp,%rax)

	vmovupd	96(%rbp,%rax), %ymm4
	vmovupd	96(%rdx,%rax), %ymm5
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, 96(%rbp,%rax)

	addq	$128, %rax
	subq	$128, %rcx
	jmp	.Lupdate_16

	/* Four-double vectors. */
.Lupdate_4:
	cmpq	$32, %rcx
	jb	.Lupdate_scalar_test

	vmovupd	0(%rbp,%rax), %ymm4
	vmovupd	0(%rdx,%rax), %ymm5
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, 0(%rbp,%rax)

	addq	$32, %rax
	subq	$32, %rcx
	jmp	.Lupdate_4

.Lupdate_scalar_test:
	testq	%rcx, %rcx
	jz	.Lupdate_done

	/* At most three scalar columns remain. */
.Lupdate_scalar:
	vmovsd	0(%rbp,%rax), %xmm4
	vmovsd	0(%rdx,%rax), %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, 0(%rbp,%rax)

	addq	$8, %rax
	subq	$8, %rcx
	jne	.Lupdate_scalar

.Lupdate_done:
	addq	%r8, %rsi		/* next A[k,i] */
	addq	%r9, %rdx		/* next row of B */
	decq	%rdi
	jnz	.Lnext_k

	/* Multiply the completed output row by alpha. */
.Lscale_row:
	xorl	%eax, %eax
	movq	%r9, %rcx

.Lscale_16:
	cmpq	$128, %rcx
	jb	.Lscale_4

	vmovupd	0(%rbp,%rax), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vmovupd	%ymm4, 0(%rbp,%rax)

	vmovupd	32(%rbp,%rax), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vmovupd	%ymm4, 32(%rbp,%rax)

	vmovupd	64(%rbp,%rax), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vmovupd	%ymm4, 64(%rbp,%rax)

	vmovupd	96(%rbp,%rax), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vmovupd	%ymm4, 96(%rbp,%rax)

	addq	$128, %rax
	subq	$128, %rcx
	jmp	.Lscale_16

.Lscale_4:
	cmpq	$32, %rcx
	jb	.Lscale_scalar_test

	vmovupd	0(%rbp,%rax), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vmovupd	%ymm4, 0(%rbp,%rax)

	addq	$32, %rax
	subq	$32, %rcx
	jmp	.Lscale_4

.Lscale_scalar_test:
	testq	%rcx, %rcx
	jz	.Lscale_done

.Lscale_scalar:
	vmovsd	0(%rbp,%rax), %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vmovsd	%xmm4, 0(%rbp,%rax)

	addq	$8, %rax
	subq	$8, %rcx
	jne	.Lscale_scalar

.Lscale_done:
	addq	%r9, %rbp		/* &B[i+1,0] */

	/*
	 * Advancing i by one advances &A[i+1,i] by m+1 doubles:
	 *   ((i+2)*m + (i+1)) - ((i+1)*m + i) = m+1.
	 */
	addq	%r8, %r10
	addq	$8, %r10

	incq	%rbx
	cmpq	%r14, %rbx
	jne	.Louter_i

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
