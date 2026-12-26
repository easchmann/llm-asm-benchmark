	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		/* time steps remaining */
	movq	%rsi, %rbx
	salq	$3, %rbx		/* row stride = 8*n */
	leaq	-2(%rsi), %r15		/* interior extent m = n-2 */
	movq	%rdx, %r12		/* current source */
	movq	%rcx, %r13		/* current destination */
	vbroadcastsd	.LC0(%rip), %ymm0

.Ltime_loop:
	movl	$2, %edi		/* two passes per time step */

.Lpass_loop:
	leaq	8(%r12,%rbx), %r8	/* source element (1,1) */
	leaq	8(%r13,%rbx), %r9	/* destination element (1,1) */
	movq	%r15, %r10		/* interior rows remaining */

.Lrow_loop:
	movq	%r15, %r11		/* interior elements remaining */

.Lvector_test:
	cmpq	$4, %r11
	jl	.Lscalar_test

	movq	%r8, %rax
	subq	%rbx, %rax		/* address of upward row */

	vmovupd	(%r8), %ymm1
	vaddpd	-8(%r8), %ymm1, %ymm1
	vaddpd	8(%r8), %ymm1, %ymm1
	vaddpd	(%r8,%rbx), %ymm1, %ymm1
	vaddpd	(%rax), %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9)

	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %r11
	jmp	.Lvector_test

.Lscalar_test:
	testq	%r11, %r11
	jz	.Lrow_done

.Lscalar_loop:
	movq	%r8, %rax
	subq	%rbx, %rax		/* address of upward row */

	vmovsd	(%r8), %xmm1
	vaddsd	-8(%r8), %xmm1, %xmm1
	vaddsd	8(%r8), %xmm1, %xmm1
	vaddsd	(%r8,%rbx), %xmm1, %xmm1
	vaddsd	(%rax), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9)

	addq	$8, %r8
	addq	$8, %r9
	decq	%r11
	jnz	.Lscalar_loop

.Lrow_done:
	addq	$16, %r8		/* skip both row boundaries */
	addq	$16, %r9
	decq	%r10
	jnz	.Lrow_loop

	xchgq	%r12, %r13		/* reverse source and destination */
	decq	%rdi
	jnz	.Lpass_loop

	decq	%r14
	jnz	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
