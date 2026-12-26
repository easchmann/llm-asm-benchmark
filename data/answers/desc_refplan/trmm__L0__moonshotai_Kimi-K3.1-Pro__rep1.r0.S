	.text
	.globl trmm
	.type trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12

	/* r12 = largest multiple of 4 not exceeding n. */
	movq	%rsi, %r12
	andq	$-4, %r12

	/* ymm0 = [alpha, alpha, alpha, alpha]; xmm0 still has alpha. */
	vbroadcastsd	%xmm0, %ymm0

	xorl	%r9d, %r9d		/* i = 0 */
	movq	%rcx, %r8		/* r8 = &B[i][0] */

.Lrow_loop:
	/* k = i + 1; skip the accumulation if k >= m. */
	leaq	1(%r9), %r11
	cmpq	%rdi, %r11
	jge	.Lscale_row

	/* rax = &A[k][i], r10 = &B[k][0]. */
	movq	%r11, %rax
	imulq	%rdi, %rax
	addq	%r9, %rax
	leaq	(%rdx,%rax,8), %rax
	leaq	(%r8,%rsi,8), %r10

.Lk_loop:
	vbroadcastsd	(%rax), %ymm2
	xorl	%ebx, %ebx		/* j = 0 */

	cmpq	%r12, %rbx
	jae	.Lk_scalar_test

.Lk_vector_loop:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmovupd	(%r10,%rbx,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jb	.Lk_vector_loop

.Lk_scalar_test:
	cmpq	%rsi, %rbx
	jae	.Lnext_k

.Lk_scalar_loop:
	vmovsd	(%r8,%rbx,8), %xmm3
	vmovsd	(%r10,%rbx,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)

	incq	%rbx
	cmpq	%rsi, %rbx
	jb	.Lk_scalar_loop

.Lnext_k:
	incq	%r11
	leaq	(%rax,%rdi,8), %rax	/* advance A by one row */
	leaq	(%r10,%rsi,8), %r10	/* advance B by one row */
	cmpq	%rdi, %r11
	jl	.Lk_loop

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
	leaq	(%r8,%rsi,8), %r8
	cmpq	%rdi, %r9
	jl	.Lrow_loop

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
