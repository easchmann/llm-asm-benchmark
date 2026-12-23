	.text
	.globl	gesummv
	.type	gesummv, @function

/* 
   System V calling convention:
   rdi = n
   xmm0 = alpha
   xmm1 = beta
   rcx = A
   r8 = B
   r9 = tmp
   8(%rsp) = x
   16(%rsp) = y
*/

gesummv:
	push	%rbp
	movq	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	subq	$24, %rsp

	/* Save alpha and beta to stack */
	movsd	%xmm0, -8(%rbp)
	movsd	%xmm1, -16(%rbp)

	/* Load pointers to x and y from stack */
	movq	16(%rbp), %r10		/* x */
	movq	24(%rbp), %r11		/* y */

	/* Save n to a callee-saved register */
	movq	%rdi, %rbx		/* n */

	/* Step 1: compute tmp = A*x */
	xorl	%r12d, %r12d		/* i = 0 */
.Lloop_i:
	cmpq	%rbx, %r12
	jge	.Lend_i

	/* compute sum for tmp[i] = sum_j A[i][j]*x[j] */
	xorpd	%xmm2, %xmm2		/* sum = 0.0 */
	xorl	%r13d, %r13d		/* j = 0 */
	
	/* Compute row pointer for A[i] */
	movq	%r12, %r14
	imulq	%rbx, %r14		/* i*n */
	leaq	(%rcx,%r14,8), %r14	/* A + i*n*8 */

.Lloop_j:
	cmpq	%rbx, %r13
	jge	.Lend_j

	/* load A[i][j] and x[j] */
	movsd	(%r14,%r13,8), %xmm3
	movsd	(%r10,%r13,8), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	incq	%r13
	jmp	.Lloop_j
.Lend_j:
	/* store tmp[i] */
	movsd	%xmm2, (%r9,%r12,8)

	incq	%r12
	jmp	.Lloop_i
.Lend_i:

	/* Reload alpha and beta */
	movsd	-8(%rbp), %xmm0
	movsd	-16(%rbp), %xmm1

	/* Step 2: compute y = alpha*(A*x) + beta*(B*x) */
	xorl	%r12d, %r12d		/* i = 0 */
.Lloop_y:
	cmpq	%rbx, %r12
	jge	.Lend_y

	/* compute sum_b = sum_j B[i][j]*x[j] */
	xorpd	%xmm2, %xmm2		/* sum_b = 0 */
	xorl	%r13d, %r13d
	
	/* Compute row pointer for B[i] */
	movq	%r12, %r14
	imulq	%rbx, %r14		/* i*n */
	leaq	(%r8,%r14,8), %r14	/* B + i*n*8 */

.Lloop_jb:
	cmpq	%rbx, %r13
	jge	.Lend_jb
	movsd	(%r14,%r13,8), %xmm3
	movsd	(%r10,%r13,8), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2
	incq	%r13
	jmp	.Lloop_jb
.Lend_jb:

	/* now compute y[i] = alpha*tmp[i] + beta*sum_b */
	movsd	(%r9,%r12,8), %xmm3	/* tmp[i] */
	mulsd	%xmm0, %xmm3		/* alpha*tmp[i] */
	mulsd	%xmm1, %xmm2		/* beta*sum_b */
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r11,%r12,8)	/* store y[i] */

	incq	%r12
	jmp	.Lloop_y
.Lend_y:

	/* restore registers and return */
	addq	$24, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	gesummv, .-gesummv
