	.text
	.globl	gesummv
	.type	gesummv, @function

/* 
   Register usage:
   rdi = n
   rsi = alpha (double)
   rdx = beta (double)
   rcx = A
   r8  = B
   r9  = tmp
   rsp+8  = x
   rsp+16 = y
*/

gesummv:
	push	%rbp
	movq	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	subq	$8, %rsp

	/* load alpha and beta into xmm0 and xmm1 */
	movsd	%xmm0, -8(%rbp)
	movsd	%xmm1, -16(%rbp)
	movsd	-8(%rbp), %xmm0
	movsd	-16(%rbp), %xmm1

	/* Load pointer to x and y from stack */
	movq	16(%rbp), %r10		/* x */
	movq	24(%rbp), %r11		/* y */

	/* n in rdi, alpha in xmm0, beta in xmm1 */

	/* Step 1: compute tmp = A*x */
	xorl	%r12d, %r12d		/* i = 0 */
.Lloop_i:
	cmpl	%r12d, %edi
	jle	.Lend_i

	/* compute sum for tmp[i] = sum_j A[i][j]*x[j] */
	xorpd	%xmm2, %xmm2		/* sum = 0.0 */
	xorl	%r13d, %r13d		/* j = 0 */
	movq	%rcx, %r14		/* ptr to row A[i] */
	imulq	%rdi, %r12		/* i*n (use r12 as index offset) */
	addq	%r12, %r14		/* row i pointer*/
	/* but r12 currently i, so revert? We'll recompute properly */
	movq	%r12, %r15
	imulq	%rdi, %r15
	movq	%rcx, %r14
	addq	%r15, %r14

.Lloop_j:
	cmpl	%r13d, %edi
	jle	.Lend_j

	/* load A[i][j] and x[j] */
	movsd	(%r14,%r13,8), %xmm3
	movsd	(%r10,%r13,8), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	incl	%r13d
	jmp	.Lloop_j
.Lend_j:
	/* store tmp[i] */
	movsd	%xmm2, (%r9,%r12,8)

	incl	%r12d
	jmp	.Lloop_i
.Lend_i:

	/* Step 2: compute y = alpha*(A*x) + beta*(B*x) */
	/* We'll compute B*x and combine */

	xorl	%r12d, %r12d		/* i = 0 */
.Lloop_y:
	cmpl	%r12d, %edi
	jle	.Lend_y

	/* compute sum_b = sum_j B[i][j]*x[j] */
	xorpd	%xmm2, %xmm2		/* sum_b = 0 */
	xorl	%r13d, %r13d
	movq	%r8, %r14
	movq	%r12, %r15
	imulq	%rdi, %r15
	addq	%r15, %r14

.Lloop_jb:
	cmpl	%r13d, %edi
	jle	.Lend_jb
	movsd	(%r14,%r13,8), %xmm3
	movsd	(%r10,%r13,8), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2
	incl	%r13d
	jmp	.Lloop_jb
.Lend_jb:

	/* now compute y[i] = alpha*tmp[i] + beta*sum_b */
	movsd	(%r9,%r12,8), %xmm3	/* tmp[i] */
	mulsd	%xmm0, %xmm3		/* alpha*tmp[i] */
	mulsd	%xmm1, %xmm2		/* beta*sum_b */
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r11,%r12,8)	/* store y[i] */

	incl	%r12d
	jmp	.Lloop_y
.Lend_y:

	/* restore registers and return */
	addq	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	gesummv, .-gesummv
