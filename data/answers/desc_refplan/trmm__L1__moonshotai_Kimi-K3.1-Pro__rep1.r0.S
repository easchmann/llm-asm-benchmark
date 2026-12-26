	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12

	/* ymm0 = alpha in all four lanes; xmm0's low lane remains alpha. */
	vbroadcastsd	%xmm0, %ymm0

	/* r12 = number of columns handled by the four-wide vector loop. */
	movq	%rsi, %r12
	andq	$-4, %r12

	xorl	%r9d, %r9d		/* i = 0 */
	movq	%rcx, %r8		/* r8 = &B[i][0] */

.Lrow_loop:
	leaq	1(%r9), %r11		/* k = i + 1 */
	cmpq	%rdi, %r11
	jae	.Lscale_row		/* No rows below row i. */

	leaq	(%r8,%rsi,8), %r10	/* r10 = &B[k][0] */

	/* rax = &A[k][i] = A + 8 * (k*m + i). */
	movq	%r11, %rax
	imulq	%rdi, %rax
	addq	%r9, %rax
	leaq	(%rdx,%rax,8), %rax

.Lk_loop:
	vbroadcastsd	(%rax), %ymm2	/* A[k][i] */
	xorl	%ebx, %ebx		/* j = 0 */
	testq	%r12, %r12
	je	.Lk_scalar_check

.Lk_vector_loop:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmovupd	(%r10,%rbx,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jb	.Lk_vector_loop

.Lk_scalar_check:
	cmpq	%rsi, %rbx
	jae	.Lk_done

.Lk_scalar_loop:
	vmovsd	(%r8,%rbx,8), %xmm3
	vmovsd	(%r10,%rbx,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)

	incq	%rbx
	cmpq	%rsi, %rbx
	jb	.Lk_scalar_loop

.Lk_done:
	incq	%r11			/* ++k */
	leaq	(%r10,%rsi,8), %r10	/* Advance one B row. */
	leaq	(%rax,%rdi,8), %rax	/* Advance one A row. */
	cmpq	%rdi, %r11
	jb	.Lk_loop

.Lscale_row:
	xorl	%ebx, %ebx		/* j = 0 */
	testq	%r12, %r12
	je	.Lscale_scalar_check

.Lscale_vector_loop:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jb	.Lscale_vector_loop

.Lscale_scalar_check:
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
	incq	%r9			/* ++i */
	leaq	(%r8,%rsi,8), %r8
	cmpq	%rdi, %r9
	jb	.Lrow_loop

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
