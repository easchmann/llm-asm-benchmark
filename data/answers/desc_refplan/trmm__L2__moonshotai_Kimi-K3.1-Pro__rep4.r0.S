	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12

	/* Broadcast alpha; its low lane remains available for scalar code. */
	vbroadcastsd	%xmm0, %ymm0

	/* r12 = number of columns handled by the four-wide vector loops. */
	movq	%rsi, %r12
	andq	$-4, %r12

	xorl	%r9d, %r9d		/* i = 0 */
	movq	%rcx, %r8		/* r8 = &B[0][0] */

.Lrow_loop:
	/* Rows k > i have not yet been overwritten. */
	leaq	1(%r9), %r11		/* k = i + 1 */
	cmpq	%rdi, %r11
	jae	.Lscale_row

	/* rax = &A[k][i], r10 = &B[k][0]. */
	movq	%r11, %rax
	imulq	%rdi, %rax
	addq	%r9, %rax
	leaq	(%rdx,%rax,8), %rax
	leaq	(%r8,%rsi,8), %r10

.Lk_loop:
	vbroadcastsd	(%rax), %ymm2
	xorl	%ebx, %ebx		/* j = 0 */
	testq	%r12, %r12
	je	.Lacc_scalar_test

.Lacc_vector_loop:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmovupd	(%r10,%rbx,8), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jb	.Lacc_vector_loop

.Lacc_scalar_test:
	cmpq	%rsi, %rbx
	jae	.Lacc_done

.Lacc_scalar_loop:
	vmovsd	(%r8,%rbx,8), %xmm3
	vmovsd	(%r10,%rbx,8), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)

	incq	%rbx
	cmpq	%rsi, %rbx
	jb	.Lacc_scalar_loop

.Lacc_done:
	incq	%r11
	leaq	(%rax,%rdi,8), %rax	/* next A[k][i] */
	leaq	(%r10,%rsi,8), %r10	/* next row of B */
	cmpq	%rdi, %r11
	jb	.Lk_loop

.Lscale_row:
	/* Multiply the completed result row by alpha. */
	xorl	%ebx, %ebx
	testq	%r12, %r12
	je	.Lscale_scalar_test

.Lscale_vector_loop:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm3, %ymm0, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jb	.Lscale_vector_loop

.Lscale_scalar_test:
	cmpq	%rsi, %rbx
	jae	.Lrow_done

.Lscale_scalar_loop:
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm3, %xmm0, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)

	incq	%rbx
	cmpq	%rsi, %rbx
	jb	.Lscale_scalar_loop

.Lrow_done:
	incq	%r9
	leaq	(%r8,%rsi,8), %r8
	cmpq	%rdi, %r9
	jb	.Lrow_loop

	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
