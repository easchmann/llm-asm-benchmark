	.section	.rodata
	.p2align	3
.Lheat3d_eighth:
	.double	0.125
.Lheat3d_quarter:
	.double	0.25

	.text
	.p2align	4
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* r8 and r9 are the current source and destination arrays. */
	movq	%rdx, %r8
	movq	%rcx, %r9

	movq	%rsi, %rbx
	leaq	-2(%rsi), %rbp		/* Number of interior points per axis. */

	movq	%rsi, %r12
	shlq	$3, %r12		/* Row stride: n * sizeof(double). */
	movq	%r12, %r14
	negq	%r14			/* Negative row stride. */

	movq	%rsi, %r13
	imulq	%rsi, %r13
	shlq	$3, %r13		/* Plane stride: n*n*sizeof(double). */
	movq	%r13, %r15
	negq	%r15			/* Negative plane stride. */

	addq	%rdi, %rdi		/* Two stencil passes per time step. */

	vbroadcastsd	.Lheat3d_eighth(%rip), %ymm2
	vbroadcastsd	.Lheat3d_quarter(%rip), %ymm3

.Lpass:
	/* Start both pointers at element (1,1,1). */
	leaq	(%r12,%r13), %rax
	leaq	8(%r8,%rax), %r10
	leaq	8(%r9,%rax), %r11

	movq	%rbp, %rax		/* i count */
.Li_loop:
	movq	%rbp, %rcx		/* j count */
.Lj_loop:
	movq	%rbp, %rdx		/* k count */

	cmpq	$4, %rdx
	jb	.Lk_tail_test

	.p2align	4
.Lk_vector:
	/*
	 * result = 0.25 * center
	 *        + 0.125 * (sum of the six axis neighbours)
	 */
	vmovupd	0(%r10), %ymm0
	vmovupd	-8(%r10), %ymm1

	vmovupd	8(%r10), %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	0(%r10,%r14), %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	0(%r10,%r12), %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	0(%r10,%r15), %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	0(%r10,%r13), %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmulpd	%ymm2, %ymm1, %ymm1
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r11)

	addq	$32, %r10
	addq	$32, %r11
	subq	$4, %rdx
	cmpq	$4, %rdx
	jae	.Lk_vector

.Lk_tail_test:
	testq	%rdx, %rdx
	jz	.Lk_done

.Lk_scalar:
	vmovsd	0(%r10), %xmm0
	vmovsd	-8(%r10), %xmm1
	vaddsd	8(%r10), %xmm1, %xmm1
	vaddsd	0(%r10,%r14), %xmm1, %xmm1
	vaddsd	0(%r10,%r12), %xmm1, %xmm1
	vaddsd	0(%r10,%r15), %xmm1, %xmm1
	vaddsd	0(%r10,%r13), %xmm1, %xmm1

	vmulsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r11)

	addq	$8, %r10
	addq	$8, %r11
	decq	%rdx
	jnz	.Lk_scalar

.Lk_done:
	/* Skip the last element of this row and the first of the next. */
	addq	$16, %r10
	addq	$16, %r11
	decq	%rcx
	jnz	.Lj_loop

	/* Skip the two boundary rows between successive interior planes. */
	leaq	(%r12,%r12), %rdx
	addq	%rdx, %r10
	addq	%rdx, %r11
	decq	%rax
	jnz	.Li_loop

	/* Alternate A -> B and B -> A. */
	xchgq	%r8, %r9
	decq	%rdi
	jnz	.Lpass

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.note.GNU-stack,"",@progbits
