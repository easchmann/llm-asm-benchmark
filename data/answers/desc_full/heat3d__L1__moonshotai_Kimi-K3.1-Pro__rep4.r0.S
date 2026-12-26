	.section .rodata
	.balign 8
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
	subq	$8, %rsp

	/* r15 = time steps, r14 = n */
	movq	%rdi, %r15
	movq	%rsi, %r14

	/* Current source and destination arrays. */
	movq	%rdx, %rbx
	movq	%rcx, %rbp

	/* Row and plane strides, in bytes. */
	leaq	0(,%rsi,8), %r13
	movq	%r13, %r12
	imulq	%r14, %r12

	vbroadcastsd	.LC_eighth(%rip), %ymm6

.Ltime_loop:
	movq	$2, (%rsp)

.Lpass_loop:
	/* Start at (i,j,k) = (1,1,1). */
	leaq	(%r12,%r13), %rax
	leaq	8(%rbx,%rax), %r8
	leaq	8(%rbp,%rax), %r9

	movq	%r14, %rdi
	subq	$2, %rdi

.Li_loop:
	movq	%r14, %rsi
	subq	$2, %rsi
	xorl	%edx, %edx		/* Byte offset of the current row. */

.Lj_loop:
	leaq	(%r8,%rdx), %rcx	/* Source row, starting at k = 1. */
	leaq	(%r9,%rdx), %rax	/* Destination row. */

	movq	%r14, %r10
	subq	$2, %r10		/* Number of interior k values. */

	cmpq	$4, %r10
	jb	.Lscalar_test

.Lvector_loop:
	/* ymm0 = center, ymm3 = accumulator, ymm2 = 2 * center. */
	vmovupd	(%rcx), %ymm0
	vmovapd	%ymm0, %ymm3
	vaddpd	%ymm0, %ymm0, %ymm2

	/* i-direction contribution. */
	vmovupd	(%rcx,%r12), %ymm1
	vsubpd	%ymm2, %ymm1, %ymm1
	movq	%rcx, %r11
	subq	%r12, %r11
	vmovupd	(%r11), %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmulpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3

	/* j-direction contribution. */
	vmovupd	(%rcx,%r13), %ymm1
	vsubpd	%ymm2, %ymm1, %ymm1
	movq	%rcx, %r11
	subq	%r13, %r11
	vmovupd	(%r11), %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmulpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3

	/* k-direction contribution. */
	vmovupd	8(%rcx), %ymm1
	vsubpd	%ymm2, %ymm1, %ymm1
	vmovupd	-8(%rcx), %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmulpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3

	vmovupd	%ymm3, (%rax)

	addq	$32, %rcx
	addq	$32, %rax
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.Lvector_loop

.Lscalar_test:
	testq	%r10, %r10
	jz	.Lrow_done

.Lscalar_loop:
	vmovsd	(%rcx), %xmm0
	vmovaps	%xmm0, %xmm3
	vaddsd	%xmm0, %xmm0, %xmm2

	/* i-direction contribution. */
	vmovsd	(%rcx,%r12), %xmm1
	vsubsd	%xmm2, %xmm1, %xmm1
	movq	%rcx, %r11
	subq	%r12, %r11
	vmovsd	(%r11), %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1
	vmulsd	%xmm6, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	/* j-direction contribution. */
	vmovsd	(%rcx,%r13), %xmm1
	vsubsd	%xmm2, %xmm1, %xmm1
	movq	%rcx, %r11
	subq	%r13, %r11
	vmovsd	(%r11), %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1
	vmulsd	%xmm6, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	/* k-direction contribution. */
	vmovsd	8(%rcx), %xmm1
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	-8(%rcx), %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1
	vmulsd	%xmm6, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	vmovsd	%xmm3, (%rax)

	addq	$8, %rcx
	addq	$8, %rax
	decq	%r10
	jnz	.Lscalar_loop

.Lrow_done:
	addq	%r13, %rdx
	decq	%rsi
	jnz	.Lj_loop

	addq	%r12, %r8
	addq	%r12, %r9
	decq	%rdi
	jnz	.Li_loop

	/* Alternate A -> B and B -> A. */
	xchgq	%rbx, %rbp
	decq	(%rsp)
	jnz	.Lpass_loop

	decq	%r15
	jnz	.Ltime_loop

	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size heat3d, .-heat3d
	.section .note.GNU-stack,"",@progbits
