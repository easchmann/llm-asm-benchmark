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

	/* Each time step consists of two half-steps. */
	leaq	(%rdi,%rdi), %rdi
	vbroadcastsd	.LC0(%rip), %ymm15

	/* Vector columns start at 1 and stop before this value. */
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	incq	%rax

.Lhalf_step:
	/* Source rows 0, 1, and 2, and destination row 1. */
	movq	%rdx, %rbx
	leaq	(%rdx,%rsi,8), %r10
	leaq	(%r10,%rsi,8), %r12
	leaq	(%rcx,%rsi,8), %r11

	/* r8 = i + 1, so rows are processed while r8 < n. */
	movl	$2, %r8d

.Lrow_test:
	cmpq	%rsi, %r8
	jge	.Lhalf_step_done
	movl	$1, %r9d

.Lvector_test:
	cmpq	%rax, %r9
	jge	.Lscalar_start

	/* centre + left + right + below + above, in that order */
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
	jmp	.Lvector_test

.Lscalar_start:
	/* For the scalar loop, keep r9 = j + 1.  Thus r9 < n is
	   exactly the condition j < n - 1. */
	incq	%r9

.Lscalar_test:
	cmpq	%rsi, %r9
	jge	.Lnext_row

	vmovsd	-8(%r10,%r9,8), %xmm0
	vaddsd	-16(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	-8(%r12,%r9,8), %xmm0, %xmm0
	vaddsd	-8(%rbx,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, -8(%r11,%r9,8)

	incq	%r9
	jmp	.Lscalar_test

.Lnext_row:
	leaq	(,%rsi,8), %r9
	addq	%r9, %rbx
	addq	%r9, %r10
	addq	%r9, %r12
	addq	%r9, %r11
	incq	%r8
	jmp	.Lrow_test

.Lhalf_step_done:
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
