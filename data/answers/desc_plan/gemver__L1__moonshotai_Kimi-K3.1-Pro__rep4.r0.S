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

	/* Persistent arguments.  XMM0 = alpha, XMM1 = beta. */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %rbx		/* A */
	movq	16(%rbp), %r14		/* w */
	movq	24(%rbp), %r13		/* x */
	movq	32(%rbp), %r15		/* y */

	/*
	 * Stage 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j].
	 * RDX = u1, RCX = v1, R8 = u2, R9 = v2.
	 */
	leaq	0(,%r12,8), %rdi	/* row stride in bytes */
	movq	%r12, %r10
	andq	$-4, %r10		/* n rounded down to a multiple of 4 */
	movq	%rbx, %r11		/* current A row */
	xorl	%eax, %eax		/* i */

.Lupdate_row:
	vbroadcastsd	(%rdx,%rax,8), %ymm2	/* u1[i] */
	vbroadcastsd	(%r8,%rax,8), %ymm3	/* u2[i] */
	xorl	%esi, %esi		/* j */

.Lupdate_vector:
	cmpq	%r10, %rsi
	jae	.Lupdate_tail

	vmovupd	(%r11,%rsi,8), %ymm4
	vmovupd	(%rcx,%rsi,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	(%r9,%rsi,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rsi,8)

	addq	$4, %rsi
	jmp	.Lupdate_vector

.Lupdate_tail:
	cmpq	%r12, %rsi
	jae	.Lupdate_next_row

	vmovsd	(%r11,%rsi,8), %xmm4
	vmovsd	(%rcx,%rsi,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%rsi,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rsi,8)

	incq	%rsi
	jmp	.Lupdate_tail

.Lupdate_next_row:
	incq	%rax
	addq	%rdi, %r11
	cmpq	%r12, %rax
	jb	.Lupdate_row

	/*
	 * Stages 2 and 3:
	 * x[i] = x[i] + beta * sum_j(A[j][i]*y[j]), then x[i] += z[i].
	 * Vector lanes correspond to four consecutive output columns.
	 */
	movq	40(%rbp), %r10		/* z */
	movq	%r12, %rdi
	andq	$-4, %rdi		/* vectorized column bound */
	leaq	0(,%r12,8), %rdx	/* A row stride */
	vbroadcastsd	%xmm1, %ymm13	/* beta in all four lanes */
	xorl	%esi, %esi		/* i */

.Lx_vector_outer:
	cmpq	%rdi, %rsi
	jae	.Lx_scalar_outer

	vxorpd	%ymm2, %ymm2, %ymm2	/* four dot-product accumulators */
	leaq	(%rbx,%rsi,8), %r11	/* &A[0][i] */
	xorl	%eax, %eax		/* j */

.Lx_vector_inner:
	vmovupd	(%r11), %ymm3
	vbroadcastsd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	%rdx, %r11
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lx_vector_inner

	vmulpd	%ymm13, %ymm2, %ymm2
	vmovupd	(%r13,%rsi,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%r10,%rsi,8), %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r13,%rsi,8)

	addq	$4, %rsi
	jmp	.Lx_vector_outer

.Lx_scalar_outer:
	cmpq	%r12, %rsi
	jae	.Lw_setup

	vxorpd	%xmm2, %xmm2, %xmm2
	leaq	(%rbx,%rsi,8), %r11	/* &A[0][i] */
	xorl	%eax, %eax		/* j */

.Lx_scalar_inner:
	vmovsd	(%r11), %xmm3
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	%rdx, %r11
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lx_scalar_inner

	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r13,%rsi,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%r10,%rsi,8), %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%rsi,8)

	incq	%rsi
	jmp	.Lx_scalar_outer

	/*
	 * Stage 4: w[i] += alpha * sum_j(A[i][j]*x[j]).
	 * All elements of x are final before entering this stage.
	 */
.Lw_setup:
	movq	%r12, %rdi
	andq	$-4, %rdi		/* vectorized j bound */
	leaq	0(,%r12,8), %rdx	/* A row stride */
	movq	%rbx, %r11		/* current A row */
	xorl	%eax, %eax		/* i */

.Lw_row:
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%esi, %esi		/* j */

.Lw_vector:
	cmpq	%rdi, %rsi
	jae	.Lw_reduce

	vmovupd	(%r11,%rsi,8), %ymm3
	vmovupd	(%r13,%rsi,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$4, %rsi
	jmp	.Lw_vector

.Lw_reduce:
	/* Sum the four accumulator lanes into the low scalar lane. */
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Lw_tail:
	cmpq	%r12, %rsi
	jae	.Lw_finish_row

	vmovsd	(%r11,%rsi,8), %xmm3
	vmovsd	(%r13,%rsi,8), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	incq	%rsi
	jmp	.Lw_tail

.Lw_finish_row:
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r14,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%rax,8)

	incq	%rax
	addq	%rdx, %r11
	cmpq	%r12, %rax
	jb	.Lw_row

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
