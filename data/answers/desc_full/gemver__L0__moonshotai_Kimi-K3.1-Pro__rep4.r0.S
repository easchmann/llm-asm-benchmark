	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Floating-point arguments: alpha = xmm0, beta = xmm1. */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	16(%rbp), %r15		/* w */
	movq	24(%rbp), %r14		/* x */
	movq	32(%rbp), %rbx		/* y */

	/*
	 * A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j]
	 *
	 * rdx = u1, rcx = v1, r8 = u2, r9 = v2.
	 */
	xorl	%r10d, %r10d		/* i */
	movq	%r13, %rsi		/* current row of A */

.Lupdate_row:
	vbroadcastsd	(%rdx,%r10,8), %ymm2	/* u1[i] */
	vbroadcastsd	(%r8,%r10,8), %ymm3	/* u2[i] */
	xorl	%r11d, %r11d			/* j */

.Lupdate_vector:
	leaq	4(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lupdate_tail

	vmovupd	(%rsi,%r11,8), %ymm4
	vmulpd	(%rcx,%r11,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	(%r9,%r11,8), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%r11,8)

	addq	$4, %r11
	jmp	.Lupdate_vector

.Lupdate_tail:
	cmpq	%r12, %r11
	jge	.Lupdate_next_row

	vmovsd	(%rsi,%r11,8), %xmm4
	vmulsd	(%rcx,%r11,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r9,%r11,8), %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%r11,8)

	incq	%r11
	jmp	.Lupdate_tail

.Lupdate_next_row:
	leaq	(%rsi,%r12,8), %rsi
	incq	%r10
	cmpq	%r12, %r10
	jl	.Lupdate_row

	/*
	 * x[i] = x[i] + beta*A[j,i]*y[j].
	 *
	 * Iterate over j outside and i inside so that A is read row-wise.
	 * For each individual x[i], additions still occur in increasing j
	 * order, and the two multiplications retain their original order.
	 */
	vbroadcastsd	%xmm1, %ymm1		/* beta in every lane */
	xorl	%r10d, %r10d			/* j */
	movq	%r13, %rsi			/* row j of A */

.Lxupdate_row:
	vbroadcastsd	(%rbx,%r10,8), %ymm6	/* y[j] */
	xorl	%r11d, %r11d			/* i */

.Lxupdate_vector:
	leaq	4(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lxupdate_tail

	vmovupd	(%r14,%r11,8), %ymm4
	vmulpd	(%rsi,%r11,8), %ymm1, %ymm5
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%r11,8)

	addq	$4, %r11
	jmp	.Lxupdate_vector

.Lxupdate_tail:
	cmpq	%r12, %r11
	jge	.Lxupdate_next_row

	vmovsd	(%r14,%r11,8), %xmm4
	vmulsd	(%rsi,%r11,8), %xmm1, %xmm5
	vmulsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%r11,8)

	incq	%r11
	jmp	.Lxupdate_tail

.Lxupdate_next_row:
	leaq	(%rsi,%r12,8), %rsi
	incq	%r10
	cmpq	%r12, %r10
	jl	.Lxupdate_row

	/* x[i] = x[i] + z[i]. */
	movq	40(%rbp), %rdx			/* z */
	xorl	%r10d, %r10d			/* i */

.Laddz_vector:
	leaq	4(%r10), %rax
	cmpq	%r12, %rax
	jg	.Laddz_tail

	vmovupd	(%r14,%r10,8), %ymm4
	vaddpd	(%rdx,%r10,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%r10,8)

	addq	$4, %r10
	jmp	.Laddz_vector

.Laddz_tail:
	cmpq	%r12, %r10
	jge	.Lwsetup

	vmovsd	(%r14,%r10,8), %xmm4
	vaddsd	(%rdx,%r10,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%r10,8)

	incq	%r10
	jmp	.Laddz_tail

	/*
	 * w[i] = w[i] + alpha*A[i,j]*x[j].
	 *
	 * Keep w[i]'s running value in xmm4. Four products at a time are
	 * formed with AVX, then added in their original sequential order.
	 */
.Lwsetup:
	vbroadcastsd	%xmm0, %ymm7		/* alpha in every lane */
	xorl	%r10d, %r10d			/* i */
	movq	%r13, %rsi			/* current row of A */

.Lw_row:
	vmovsd	(%r15,%r10,8), %xmm4
	xorl	%r11d, %r11d			/* j */

.Lw_vector:
	leaq	4(%r11), %rax
	cmpq	%r12, %rax
	jg	.Lw_tail

	/* ymm5 = [p0,p1,p2,p3], where pk = alpha*A[i,j+k]*x[j+k]. */
	vmulpd	(%rsi,%r11,8), %ymm7, %ymm5
	vmulpd	(%r14,%r11,8), %ymm5, %ymm5

	vaddsd	%xmm5, %xmm4, %xmm4		/* p0 */
	vpermilpd	$1, %xmm5, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4		/* p1 */
	vextractf128	$1, %ymm5, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4		/* p2 */
	vpermilpd	$1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4		/* p3 */

	addq	$4, %r11
	jmp	.Lw_vector

.Lw_tail:
	cmpq	%r12, %r11
	jge	.Lw_store

	vmovsd	(%rsi,%r11,8), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5
	vmulsd	(%r14,%r11,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	incq	%r11
	jmp	.Lw_tail

.Lw_store:
	vmovsd	%xmm4, (%r15,%r10,8)
	leaq	(%rsi,%r12,8), %rsi
	incq	%r10
	cmpq	%r12, %r10
	jl	.Lw_row

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
