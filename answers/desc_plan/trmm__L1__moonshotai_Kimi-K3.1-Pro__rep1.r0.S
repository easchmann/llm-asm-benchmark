	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	/* Save alpha and broadcast it to all four vector lanes. */
	vmovsd	%xmm0, (%rsp)
	vbroadcastsd	(%rsp), %ymm15

	/* Save arguments and precompute byte strides. */
	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* A */
	movq	%rcx, %r15		/* B */
	leaq	0(, %rdi, 8), %r9	/* A row stride: 8*m */
	leaq	0(, %rsi, 8), %r10	/* B row stride: 8*n */

	movq	%r15, %r11		/* Address of B row i */
	leaq	(%r14, %r9), %rdi	/* Initial A coefficient: A[1][0] */
	xorl	%ebx, %ebx		/* i = 0 */

.Lrow_loop:
	xorl	%ebp, %ebp		/* j = 0 */

.Lvector_test:
	movq	%r13, %rdx
	subq	%rbp, %rdx		/* n - j */
	cmpq	$4, %rdx
	jl	.Lscalar_test

	/* Accumulate four adjacent columns of B row i. */
	vmovupd	(%r11, %rbp, 8), %ymm0

	movq	%r12, %r8
	subq	%rbx, %r8
	decq	%r8			/* C = m - i - 1 */
	testq	%r8, %r8
	jz	.Lvector_scale

	movq	%rdi, %rax		/* &A[i+1][i] */
	leaq	(%r11, %r10), %rcx
	leaq	(%rcx, %rbp, 8), %rcx	/* &B[i+1][j] */

.Lvector_k_loop:
	vbroadcastsd	(%rax), %ymm2
	vmovupd	(%rcx), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	%r9, %rax
	addq	%r10, %rcx
	decq	%r8
	jnz	.Lvector_k_loop

.Lvector_scale:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11, %rbp, 8)
	addq	$4, %rbp
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%r13, %rbp
	jge	.Lrow_done

	vmovsd	(%r11, %rbp, 8), %xmm0

	movq	%r12, %r8
	subq	%rbx, %r8
	decq	%r8			/* C = m - i - 1 */
	testq	%r8, %r8
	jz	.Lscalar_scale

	movq	%rdi, %rax		/* &A[i+1][i] */
	leaq	(%r11, %r10), %rcx
	leaq	(%rcx, %rbp, 8), %rcx	/* &B[i+1][j] */

.Lscalar_k_loop:
	vmovsd	(%rax), %xmm2
	vmovsd	(%rcx), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	%r9, %rax
	addq	%r10, %rcx
	decq	%r8
	jnz	.Lscalar_k_loop

.Lscalar_scale:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11, %rbp, 8)
	incq	%rbp
	jmp	.Lscalar_test

.Lrow_done:
	addq	%r10, %r11		/* Advance to the next B row */
	incq	%rbx
	cmpq	%r12, %rbx
	jge	.Ldone

	/* Advance &A[i+1][i] to &A[i+2][i+1]. */
	leaq	8(%rdi, %r9), %rdi
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
