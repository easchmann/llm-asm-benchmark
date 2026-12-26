	.section .rodata
	.p2align 3
.LC_eighth:
	.double 0.125

	.text
	.p2align 4
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Two half-steps per time step. */
	addq	%rdi, %rdi

	/* Bytes in one complete i-plane. */
	movq	%rsi, %r15
	imulq	%rsi, %r15
	shlq	$3, %r15

	vbroadcastsd	.LC_eighth(%rip), %ymm15

.Lhalf_step:
	movq	$1, %r8			/* i = 1 */

.Li_loop:
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r8
	jge	.Lhalf_step_done

	movq	$1, %r9			/* j = 1 */

.Lj_loop:
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r9
	jge	.Lj_done

	/*
	 * Form the source and destination pointers for line (i,j,0):
	 * byte offset = 8 * ((i*n + j)*n).
	 */
	movq	%r8, %rax
	imulq	%rsi, %rax
	addq	%r9, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax

	movq	%rax, %r14
	addq	%rdx, %rax		/* source line */
	addq	%rcx, %r14		/* destination line */

	movq	%rax, %rbx
	subq	%r15, %rbx		/* line (i-1,j) */
	leaq	(%rax,%r15), %rbp	/* line (i+1,j) */

	movq	%rsi, %r13
	shlq	$3, %r13		/* bytes per j-line */
	movq	%rax, %r12
	subq	%r13, %r12		/* line (i,j-1) */
	addq	%rax, %r13		/* line (i,j+1) */

	/* Vector endpoint: 1 + ((n-2) & -4). */
	movq	%rsi, %r11
	subq	$2, %r11
	andq	$-4, %r11
	incq	%r11

	movq	$1, %r10		/* k = 1 */

.Lvector_test:
	cmpq	%r11, %r10
	jge	.Lscalar_setup

	/* ymm0 = centre, ymm2 = centre + centre. */
	vmovupd	(%rax,%r10,8), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm2

	/* d_i = A(i+1,j,k) - 2*c + A(i-1,j,k). */
	vmovupd	(%rbp,%r10,8), %ymm1
	vsubpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%rbx,%r10,8), %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	/* d_j = A(i,j+1,k) - 2*c + A(i,j-1,k). */
	vmovupd	(%r13,%r10,8), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%r12,%r10,8), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	/* d_k = A(i,j,k+1) - 2*c + A(i,j,k-1). */
	vmovupd	8(%rax,%r10,8), %ymm4
	vsubpd	%ymm2, %ymm4, %ymm4
	vmovupd	-8(%rax,%r10,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4

	/* ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + c. */
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1

	vmovupd	%ymm1, (%r14,%r10,8)
	addq	$4, %r10
	jmp	.Lvector_test

.Lscalar_setup:
	leaq	-1(%rsi), %r11		/* scalar endpoint: n-1 */

.Lscalar_test:
	cmpq	%r11, %r10
	jge	.Lrow_done

	vmovsd	(%rax,%r10,8), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm2

	vmovsd	(%rbp,%r10,8), %xmm1
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%rbx,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	vmovsd	(%r13,%r10,8), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%r12,%r10,8), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	vmovsd	8(%rax,%r10,8), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vmovsd	-8(%rax,%r10,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	vmulsd	%xmm15, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1

	vmovsd	%xmm1, (%r14,%r10,8)
	incq	%r10
	jmp	.Lscalar_test

.Lrow_done:
	incq	%r9
	jmp	.Lj_loop

.Lj_done:
	incq	%r8
	jmp	.Li_loop

.Lhalf_step_done:
	xchgq	%rdx, %rcx		/* swap source and destination */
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
