	.text
	.p2align 4
	.globl mm2
	.type mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	/* Save the scalar arguments and stack-passed pointers. */
	movsd	%xmm0, -48(%rbp)	/* alpha */
	movsd	%xmm1, -56(%rbp)	/* beta  */
	movq	16(%rbp), %r14		/* B */
	movq	24(%rbp), %r15		/* C */
	movq	32(%rbp), %rbx		/* D */
	movq	%r8, %r12		/* tmp base */
	movq	%r9, %r13		/* current A row */

	/*
	 * tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	 *
	 * rdi = ni, rsi = nj, rdx = nk, rcx = nl throughout.
	 */
	movq	%rdi, %r9		/* remaining rows */
	movq	%r12, %r8		/* current tmp row */

.Ltmp_row:
	xorl	%r10d, %r10d		/* j */

.Ltmp_vector_test:
	leaq	4(%r10), %rax
	cmpq	%rsi, %rax
	jg	.Ltmp_scalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r14,%r10,8), %r11	/* &B[0][j] */
	xorl	%eax, %eax		/* k */

.Ltmp_vector_k:
	vbroadcastsd	(%r13,%rax,8), %ymm1
	vmovupd	(%r11), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	leaq	(%r11,%rsi,8), %r11
	incq	%rax
	cmpq	%rdx, %rax
	jb	.Ltmp_vector_k

	vbroadcastsd	-48(%rbp), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Ltmp_vector_test

.Ltmp_scalar_test:
	cmpq	%rsi, %r10
	jae	.Ltmp_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r14,%r10,8), %r11
	xorl	%eax, %eax

.Ltmp_scalar_k:
	vmovsd	(%r13,%rax,8), %xmm1
	vmulsd	(%r11), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	(%r11,%rsi,8), %r11
	incq	%rax
	cmpq	%rdx, %rax
	jb	.Ltmp_scalar_k

	vmulsd	-48(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%r10,8)
	incq	%r10
	jmp	.Ltmp_scalar_test

.Ltmp_row_done:
	leaq	(%r13,%rdx,8), %r13	/* next A row */
	leaq	(%r8,%rsi,8), %r8	/* next tmp row */
	decq	%r9
	jnz	.Ltmp_row

	/*
	 * D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
	 * Here the inner dimension is nj and the row length is nl.
	 */
	movq	%rdi, %r13		/* remaining rows */
	movq	%r12, %r8		/* current tmp row */
	movq	%rbx, %r9		/* current D row */

.Ld_row:
	xorl	%r10d, %r10d		/* j */

.Ld_vector_test:
	leaq	4(%r10), %rax
	cmpq	%rcx, %rax
	jg	.Ld_scalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r15,%r10,8), %r11	/* &C[0][j] */
	xorl	%eax, %eax		/* k */

.Ld_vector_k:
	vbroadcastsd	(%r8,%rax,8), %ymm1
	vmovupd	(%r11), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	leaq	(%r11,%rcx,8), %r11
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Ld_vector_k

	vbroadcastsd	-56(%rbp), %ymm1
	vmovupd	(%r9,%r10,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%r10,8)
	addq	$4, %r10
	jmp	.Ld_vector_test

.Ld_scalar_test:
	cmpq	%rcx, %r10
	jae	.Ld_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r15,%r10,8), %r11
	xorl	%eax, %eax

.Ld_scalar_k:
	vmovsd	(%r8,%rax,8), %xmm1
	vmulsd	(%r11), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	(%r11,%rcx,8), %r11
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Ld_scalar_k

	vmovsd	(%r9,%r10,8), %xmm2
	vmulsd	-56(%rbp), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%r10,8)
	incq	%r10
	jmp	.Ld_scalar_test

.Ld_row_done:
	leaq	(%r8,%rsi,8), %r8	/* next tmp row */
	leaq	(%r9,%rcx,8), %r9	/* next D row */
	decq	%r13
	jnz	.Ld_row

	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm2, .-mm2

	.section .note.GNU-stack,"",@progbits
