	.section .rodata
	.p2align 3
.LC_six:
	.double 6.0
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
	subq	$32, %rsp

	/* Save the step count and copy the arguments. */
	movq	%rdi, 0(%rsp)
	movq	%rdx, %rbx		/* source, initially A */
	movq	%rcx, %rbp		/* destination, initially B */
	movq	%rsi, %r12		/* n */

	/* m = n - 2, R = 8*n, P = 8*n*n. */
	leaq	-2(%rsi), %r13
	leaq	0(,%rsi,8), %r14
	movq	%r14, %r15
	imulq	%rsi, %r15

	/* q = floor(m/4), r = m mod 4. */
	movq	%r13, %rax
	shrq	$2, %rax
	movq	%rax, 8(%rsp)
	movq	%r13, %rax
	andq	$3, %rax
	movq	%rax, 16(%rsp)

	vbroadcastsd	.LC_six(%rip), %ymm14
	vbroadcastsd	.LC_eighth(%rip), %ymm15

.Lstep:
	movq	$2, 24(%rsp)		/* two passes per step */

.Lpass:
	movq	%r13, %r8		/* remaining interior i planes */
	movq	%r15, %r10		/* i*P, initially i = 1 */

.Lplane:
	movq	%r13, %r9		/* remaining interior j rows */

	/* Offset of (i,1,1): i*P + R + 8. */
	leaq	8(%r10,%r14), %r11

.Lrow:
	leaq	(%rbx,%r11), %rsi	/* source center pointer */
	leaq	(%rbp,%r11), %rdx	/* destination center pointer */

	movq	8(%rsp), %rdi
	testq	%rdi, %rdi
	jz	.Lscalar_setup

	.p2align 4
.Lvector_loop:
	vmovupd	(%rsi), %ymm0		/* center */

	/* Sum the neighbors in the order i-, i+, j-, j+, k-, k+. */
	movq	%rsi, %rax
	subq	%r15, %rax
	vmovupd	(%rax), %ymm1

	movq	%rsi, %rax
	addq	%r15, %rax
	vmovupd	(%rax), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	movq	%rsi, %rax
	subq	%r14, %rax
	vmovupd	(%rax), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	movq	%rsi, %rax
	addq	%r14, %rax
	vmovupd	(%rax), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	vmovupd	-8(%rsi), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	vmovupd	8(%rsi), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	/* center + 0.125 * (neighbor_sum - 6*center) */
	vmulpd	%ymm14, %ymm0, %ymm2
	vsubpd	%ymm2, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rdi
	jnz	.Lvector_loop

.Lscalar_setup:
	movq	16(%rsp), %rdi
	testq	%rdi, %rdi
	jz	.Lrow_done

	.p2align 4
.Lscalar_loop:
	vmovsd	(%rsi), %xmm0

	movq	%rsi, %rax
	subq	%r15, %rax
	vmovsd	(%rax), %xmm1

	movq	%rsi, %rax
	addq	%r15, %rax
	vmovsd	(%rax), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	movq	%rsi, %rax
	subq	%r14, %rax
	vmovsd	(%rax), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	movq	%rsi, %rax
	addq	%r14, %rax
	vmovsd	(%rax), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	-8(%rsi), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	8(%rsi), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmulsd	%xmm14, %xmm0, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscalar_loop

.Lrow_done:
	addq	%r14, %r11
	decq	%r9
	jnz	.Lrow

	addq	%r15, %r10
	decq	%r8
	jnz	.Lplane

	/* Alternate source and destination after every pass. */
	xchgq	%rbx, %rbp
	decq	24(%rsp)
	jnz	.Lpass

	decq	0(%rsp)
	jnz	.Lstep

	vzeroupper
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
