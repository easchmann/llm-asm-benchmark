	.section .rodata
	.p2align 3
.LC_eighth:
	.double 0.125

	.text
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* r12 = n, r14 = plane stride in bytes, r15 = row stride in bytes. */
	movq	%rsi, %r12
	movq	%rsi, %r15
	salq	$3, %r15
	movq	%rsi, %r14
	imulq	%rsi, %r14
	salq	$3, %r14

	/* Each time step consists of two stencil passes. */
	leaq	(%rdi, %rdi), %r13
	movq	%rdx, %r8		/* source array */
	movq	%rcx, %r9		/* destination array */

	vbroadcastsd	.LC_eighth(%rip), %ymm15

.Lpass:
	/* Start at (i,j,k) = (1,1,1). */
	leaq	8(%r8, %r15), %rsi
	addq	%r14, %rsi
	leaq	8(%r9, %r15), %rdi
	addq	%r14, %rdi

	movl	$1, %r10d		/* i */

.Li_loop:
	movq	%rsi, %rcx		/* source row, k = 1 */
	movq	%rdi, %rdx		/* destination row, k = 1 */
	movl	$1, %ebp		/* j */

.Lj_loop:
	movq	%rcx, %rax		/* source pointer */
	movq	%rdx, %rbx		/* destination pointer */

	/* Vector endpoint: largest multiple of four interior elements. */
	movq	%r12, %r11
	subq	$2, %r11		/* n - 2 interior elements */
	andq	$-4, %r11
	leaq	(%rcx, %r11, 8), %r11

	cmpq	%r11, %rax
	jae	.Lscalar_setup

	.p2align 4
.Lvector_loop:
	/* ymm0 = result, initially the center value; ymm1 = 2 * center. */
	vmovupd	(%rax), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1

	/* i-direction stencil. */
	addq	%r14, %rax
	vmovupd	(%rax), %ymm2
	subq	%r14, %rax
	subq	%r14, %rax
	vmovupd	(%rax), %ymm3
	addq	%r14, %rax

	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* j-direction stencil. */
	addq	%r15, %rax
	vmovupd	(%rax), %ymm2
	subq	%r15, %rax
	subq	%r15, %rax
	vmovupd	(%rax), %ymm3
	addq	%r15, %rax

	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* k-direction stencil. */
	vmovupd	8(%rax), %ymm2
	vmovupd	-8(%rax), %ymm3
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	%ymm0, (%rbx)
	addq	$32, %rax
	addq	$32, %rbx
	cmpq	%r11, %rax
	jb	.Lvector_loop

.Lscalar_setup:
	/* Endpoint immediately after element (i,j,n-2). */
	movq	%r12, %r11
	subq	$2, %r11
	leaq	(%rcx, %r11, 8), %r11

	cmpq	%r11, %rax
	jae	.Lrow_done

	.p2align 4
.Lscalar_loop:
	vmovsd	(%rax), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1

	/* i-direction stencil. */
	addq	%r14, %rax
	vmovsd	(%rax), %xmm2
	subq	%r14, %rax
	subq	%r14, %rax
	vmovsd	(%rax), %xmm3
	addq	%r14, %rax

	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	/* j-direction stencil. */
	addq	%r15, %rax
	vmovsd	(%rax), %xmm2
	subq	%r15, %rax
	subq	%r15, %rax
	vmovsd	(%rax), %xmm3
	addq	%r15, %rax

	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	/* k-direction stencil. */
	vmovsd	8(%rax), %xmm2
	vmovsd	-8(%rax), %xmm3
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmovsd	%xmm0, (%rbx)
	addq	$8, %rax
	addq	$8, %rbx
	cmpq	%r11, %rax
	jb	.Lscalar_loop

.Lrow_done:
	addq	%r15, %rcx
	addq	%r15, %rdx
	incq	%rbp
	leaq	1(%rbp), %r11
	cmpq	%r12, %r11
	jl	.Lj_loop

	addq	%r14, %rsi
	addq	%r14, %rdi
	incq	%r10
	leaq	1(%r10), %r11
	cmpq	%r12, %r11
	jl	.Li_loop

	/* Alternate A -> B and B -> A. */
	xchgq	%r8, %r9
	decq	%r13
	jne	.Lpass

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size heat3d, .-heat3d
	.section .note.GNU-stack,"",@progbits
