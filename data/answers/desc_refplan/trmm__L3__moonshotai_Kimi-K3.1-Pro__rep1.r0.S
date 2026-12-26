	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12

	/* r12 = n rounded down to a multiple of four. */
	movq	%rsi, %r12
	andq	$-4, %r12

	/* Broadcast alpha to all four lanes, preserving it in xmm0's low lane. */
	vmovddup	%xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	xorl	%r9d, %r9d		/* i = 0 */
	movq	%rcx, %r8		/* r8 = &B[0][0] */

.Lrow_loop:
	leaq	1(%r9), %r11		/* k = i + 1 */
	cmpq	%rdi, %r11
	jae	.Lscale_row		/* No rows below row i. */

	/* rax = &A[k][i]. */
	movq	%r11, %rax
	imulq	%rdi, %rax
	addq	%r9, %rax
	leaq	(%rdx,%rax,8), %rax

	/* r10 = &B[k][0]. */
	movq	%r11, %r10
	imulq	%rsi, %r10
	leaq	(%rcx,%r10,8), %r10

.Lk_loop:
	vbroadcastsd	(%rax), %ymm2	/* A[k][i] */
	xorl	%ebx, %ebx		/* j = 0 */

	cmpq	%r12, %rbx
	jae	.Lupdate_scalar_test

.Lupdate_vector_loop:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmovupd	(%r10,%rbx,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jb	.Lupdate_vector_loop

.Lupdate_scalar_test:
	cmpq	%rsi, %rbx
	jae	.Lnext_k

.Lupdate_scalar_loop:
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	(%r10,%rbx,8), %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)

	incq	%rbx
	cmpq	%rsi, %rbx
	jb	.Lupdate_scalar_loop

.Lnext_k:
	incq	%r11
	leaq	(%rax,%rdi,8), %rax	/* Advance one row in A. */
	leaq	(%r10,%rsi,8), %r10	/* Advance one row in B. */
	cmpq	%rdi, %r11
	jb	.Lk_loop

.Lscale_row:
	xorl	%ebx, %ebx		/* j = 0 */
	cmpq	%r12, %rbx
	jae	.Lscale_scalar_test

.Lscale_vector_loop:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jb	.Lscale_vector_loop

.Lscale_scalar_test:
	cmpq	%rsi, %rbx
	jae	.Lnext_row

.Lscale_scalar_loop:
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)

	incq	%rbx
	cmpq	%rsi, %rbx
	jb	.Lscale_scalar_loop

.Lnext_row:
	incq	%r9
	leaq	(%r8,%rsi,8), %r8	/* r8 = &B[i][0] */
	cmpq	%rdi, %r9
	jb	.Lrow_loop

	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
