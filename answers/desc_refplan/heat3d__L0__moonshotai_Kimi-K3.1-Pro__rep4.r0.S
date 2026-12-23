	.section .rodata
	.p2align 3
.LC_eighth:
	.double 0.125

	.text
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Two half-steps per time step: A -> B, then B -> A. */
	addq	%rdi, %rdi

	/* Bytes in one i-plane. */
	movq	%rsi, %r15
	imulq	%rsi, %r15
	shlq	$3, %r15

	/* First k after the complete four-element vector blocks. */
	movq	%rsi, %r11
	subq	$2, %r11
	andq	$-4, %r11
	incq	%r11

	vbroadcastsd	.LC_eighth(%rip), %ymm15

.Lhalf_step:
	movl	$1, %r8d			/* i = 1 */

.Li_loop:
	movl	$1, %r9d			/* j = 1 */

.Lj_loop:
	/* Form the line address offset 8 * ((i*n + j)*n). */
	movq	%r8, %rax
	imulq	%rsi, %rax
	addq	%r9, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax

	leaq	(%rcx,%rax), %r14		/* destination line (i,j,0) */
	addq	%rdx, %rax			/* source line (i,j,0) */

	movq	%rax, %rbx
	subq	%r15, %rbx			/* source line (i-1,j,0) */
	leaq	(%rax,%r15), %rbp		/* source line (i+1,j,0) */

	movq	%rsi, %r10
	shlq	$3, %r10			/* bytes in one j-line */
	movq	%rax, %r12
	subq	%r10, %r12			/* source line (i,j-1,0) */
	leaq	(%rax,%r10), %r13		/* source line (i,j+1,0) */

	movl	$1, %r10d			/* k = 1 */

.Lvector_test:
	cmpq	%r11, %r10
	jge	.Lscalar_setup

	/* ymm0 = centre, ymm1 = centre + centre. */
	vmovupd	(%rax,%r10,8), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1

	/* ymm2 = 0.125 * (A(i+1,j,k) - 2*c + A(i-1,j,k)). */
	vmovupd	(%rbp,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rbx,%r10,8), %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2

	/* Add the j-direction contribution. */
	vmovupd	(%r13,%r10,8), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%r12,%r10,8), %ymm3, %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	/* Add the k-direction contribution, then the centre last. */
	vmovupd	8(%rax,%r10,8), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vaddpd	-8(%rax,%r10,8), %ymm3, %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2

	vmovupd	%ymm2, (%r14,%r10,8)
	addq	$4, %r10
	jmp	.Lvector_test

.Lscalar_setup:
	/*
	 * In the scalar loop r10 = k + 1.  Thus the loop condition is
	 * simply r10 < n, and the centre is at displacement -8.
	 */
	incq	%r10

.Lscalar_test:
	cmpq	%rsi, %r10
	jge	.Lrow_done

	vmovsd	-8(%rax,%r10,8), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1

	/* i-direction contribution. */
	vmovsd	-8(%rbp,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	-8(%rbx,%r10,8), %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2

	/* j-direction contribution. */
	vmovsd	-8(%r13,%r10,8), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	-8(%r12,%r10,8), %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	/* k-direction contribution, followed by the centre. */
	vmovsd	(%rax,%r10,8), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	-16(%rax,%r10,8), %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2

	vmovsd	%xmm2, -8(%r14,%r10,8)
	incq	%r10
	jmp	.Lscalar_test

.Lrow_done:
	incq	%r9
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r9
	jl	.Lj_loop

	incq	%r8
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r8
	jl	.Li_loop

	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
