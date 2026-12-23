	.text
	.globl	gemver
	.type	gemver, @function
	.p2align 4
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/*
	 * Entry arguments:
	 *   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	 *   xmm0 = alpha, xmm1 = beta
	 * Stack arguments are loaded before any further stack adjustment.
	 */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	56(%rsp), %r15		/* w */
	movq	64(%rsp), %r14		/* x */
	movq	72(%rsp), %rbx		/* y */
	movq	80(%rsp), %rbp		/* z */

	vbroadcastsd	%xmm0, %ymm15	/* alpha in every lane */
	vbroadcastsd	%xmm1, %ymm14	/* beta in every lane */

	movq	%r12, %r11
	andq	$-4, %r11		/* n rounded down to a multiple of 4 */

	/*
	 * A[i,j] = (A[i,j] + u1[i]*v1[j]) + u2[i]*v2[j]
	 */
	movq	%r13, %rsi		/* current A row */
	xorl	%edi, %edi		/* i */
.Lphase1_row:
	vbroadcastsd	(%rdx,%rdi,8), %ymm4
	vbroadcastsd	(%r8,%rdi,8), %ymm5
	xorl	%eax, %eax		/* j */

.Lphase1_vector_test:
	cmpq	%r11, %rax
	jae	.Lphase1_scalar_test

	vmovupd	(%rcx,%rax,8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	(%r9,%rax,8), %ymm1
	vmulpd	%ymm5, %ymm1, %ymm1
	vmovupd	(%rsi,%rax,8), %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)

	addq	$4, %rax
	jmp	.Lphase1_vector_test

.Lphase1_scalar_test:
	cmpq	%r12, %rax
	jae	.Lphase1_row_done

	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vmovsd	(%rsi,%rax,8), %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)

	incq	%rax
	jmp	.Lphase1_scalar_test

.Lphase1_row_done:
	leaq	(%rsi,%r12,8), %rsi
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase1_row

	/*
	 * x[i] = x[i] + (beta*A[j,i])*y[j]
	 *
	 * Interchange the i and j loops. Four j rows are processed together,
	 * retaining the original j ordering for every element of x.
	 */
	movq	%r13, %rsi		/* current A row */
	xorl	%edi, %edi		/* j */
	movq	%r12, %r10
	shlq	$3, %r10		/* A row stride in bytes */
	movq	%r12, %rdx
	andq	$-4, %rdx		/* number of j rows in groups of four */

.Lphase2_group_test:
	cmpq	%rdx, %rdi
	jae	.Lphase2_tail_test

	leaq	(%rsi,%r10), %rcx	/* row j+1 */
	leaq	(%rcx,%r10), %r8	/* row j+2 */
	leaq	(%r8,%r10), %r9		/* row j+3 */

	vbroadcastsd	0(%rbx,%rdi,8), %ymm3
	vbroadcastsd	8(%rbx,%rdi,8), %ymm4
	vbroadcastsd	16(%rbx,%rdi,8), %ymm5
	vbroadcastsd	24(%rbx,%rdi,8), %ymm6

	xorl	%eax, %eax		/* i */

.Lphase2_group_vector_test:
	cmpq	%r11, %rax
	jae	.Lphase2_group_scalar_test

	vmovupd	(%r14,%rax,8), %ymm7

	vmovupd	(%rsi,%rax,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm7, %ymm7

	vmovupd	(%rcx,%rax,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm7, %ymm7

	vmovupd	(%r8,%rax,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm7, %ymm7

	vmovupd	(%r9,%rax,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm6, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm7, %ymm7

	vmovupd	%ymm7, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lphase2_group_vector_test

.Lphase2_group_scalar_test:
	cmpq	%r12, %rax
	jae	.Lphase2_group_done

	vmovsd	(%r14,%rax,8), %xmm7

	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm7, %xmm7

	vmovsd	(%rcx,%rax,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm7, %xmm7

	vmovsd	(%r8,%rax,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm7, %xmm7

	vmovsd	(%r9,%rax,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm7, %xmm7

	vmovsd	%xmm7, (%r14,%rax,8)
	incq	%rax
	jmp	.Lphase2_group_scalar_test

.Lphase2_group_done:
	leaq	(%r9,%r10), %rsi
	addq	$4, %rdi
	jmp	.Lphase2_group_test

	/* Remaining zero to three j rows. */
.Lphase2_tail_test:
	cmpq	%r12, %rdi
	jae	.Lphase2_done

	vbroadcastsd	(%rbx,%rdi,8), %ymm3
	xorl	%eax, %eax

.Lphase2_tail_vector_test:
	cmpq	%r11, %rax
	jae	.Lphase2_tail_scalar_test

	vmovupd	(%rsi,%rax,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vmovupd	(%r14,%rax,8), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lphase2_tail_vector_test

.Lphase2_tail_scalar_test:
	cmpq	%r12, %rax
	jae	.Lphase2_tail_row_done

	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0
	vmovsd	(%r14,%rax,8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r14,%rax,8)

	incq	%rax
	jmp	.Lphase2_tail_scalar_test

.Lphase2_tail_row_done:
	addq	%r10, %rsi
	incq	%rdi
	jmp	.Lphase2_tail_test

.Lphase2_done:
	/* x[i] += z[i] */
	xorl	%eax, %eax

.Lphase3_vector_test:
	cmpq	%r11, %rax
	jae	.Lphase3_scalar_test

	vmovupd	(%r14,%rax,8), %ymm0
	vaddpd	(%rbp,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lphase3_vector_test

.Lphase3_scalar_test:
	cmpq	%r12, %rax
	jae	.Lphase3_done

	vmovsd	(%r14,%rax,8), %xmm0
	vaddsd	(%rbp,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)

	incq	%rax
	jmp	.Lphase3_scalar_test

.Lphase3_done:
	/*
	 * w[i] = w[i] + (alpha*A[i,j])*x[j]
	 *
	 * Four matrix rows are processed together. Packing four independent
	 * rows into one vector preserves the original j ordering in each row.
	 */
	movq	%r13, %rsi
	xorl	%edi, %edi		/* i */
	movq	%r12, %r11
	andq	$-4, %r11		/* rows handled in groups of four */
	movq	%r12, %r10
	shlq	$3, %r10

.Lphase4_group_test:
	cmpq	%r11, %rdi
	jae	.Lphase4_tail_test

	leaq	(%rsi,%r10), %r8	/* row i+1 */
	leaq	(%r8,%r10), %r9		/* row i+2 */
	leaq	(%r9,%r10), %rcx	/* row i+3 */

	vmovupd	(%r15,%rdi,8), %ymm4	/* four w accumulators */
	xorl	%eax, %eax		/* j */

.Lphase4_group_j:
	vmovsd	(%rsi,%rax,8), %xmm0
	vmovhpd	(%r8,%rax,8), %xmm0, %xmm0
	vmovsd	(%r9,%rax,8), %xmm1
	vmovhpd	(%rcx,%rax,8), %xmm1, %xmm1
	vinsertf128	$1, %xmm1, %ymm0, %ymm0

	vbroadcastsd	(%r14,%rax,8), %ymm3
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4

	incq	%rax
	cmpq	%r12, %rax
	jb	.Lphase4_group_j

	vmovupd	%ymm4, (%r15,%rdi,8)
	leaq	(%rcx,%r10), %rsi
	addq	$4, %rdi
	jmp	.Lphase4_group_test

	/* Remaining zero to three matrix rows. */
.Lphase4_tail_test:
	cmpq	%r12, %rdi
	jae	.Lphase4_done

	vmovsd	(%r15,%rdi,8), %xmm2
	xorl	%eax, %eax

.Lphase4_tail_j:
	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmulsd	(%r14,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2

	incq	%rax
	cmpq	%r12, %rax
	jb	.Lphase4_tail_j

	vmovsd	%xmm2, (%r15,%rdi,8)
	addq	%r10, %rsi
	incq	%rdi
	jmp	.Lphase4_tail_test

.Lphase4_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
