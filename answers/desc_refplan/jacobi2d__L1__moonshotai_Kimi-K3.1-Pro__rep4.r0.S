	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12

	/* Each full time step consists of two half-steps. */
	addq	%rdi, %rdi
	vbroadcastsd	.LC0(%rip), %ymm15

.Lhalf_step:
	/* Establish pointers to source rows 0, 1, and 2, and destination row 1. */
	leaq	0(,%rsi,8), %rax
	movq	%rdx, %rbx
	leaq	(%rdx,%rax), %r10
	leaq	(%r10,%rax), %r12
	leaq	(%rcx,%rax), %r11
	movq	$1, %r8

.Lrow_loop:
	/* Continue while i < n - 1. */
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r8
	jge	.Lhalf_step_done

	movq	$1, %r9

	/* Vector loop end: 1 + ((n - 2) & -4). */
	movq	%rsi, %rax
	subq	$2, %rax
	andq	$-4, %rax
	addq	$1, %rax

.Lvector_loop:
	cmpq	%rax, %r9
	jge	.Lscalar_setup

	vmovupd	(%r10,%r9,8), %ymm0
	vmovupd	-8(%r10,%r9,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r10,%r9,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r12,%r9,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rbx,%r9,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	jmp	.Lvector_loop

.Lscalar_setup:
	leaq	-1(%rsi), %rax

.Lscalar_loop:
	cmpq	%rax, %r9
	jge	.Lrow_done

	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	jmp	.Lscalar_loop

.Lrow_done:
	leaq	0(,%rsi,8), %rax
	addq	%rax, %r10
	addq	%rax, %rbx
	addq	%rax, %r12
	addq	%rax, %r11
	incq	%r8
	jmp	.Lrow_loop

.Lhalf_step_done:
	xchgq	%rdx, %rcx
	decq	%rdi
	jne	.Lhalf_step

	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
