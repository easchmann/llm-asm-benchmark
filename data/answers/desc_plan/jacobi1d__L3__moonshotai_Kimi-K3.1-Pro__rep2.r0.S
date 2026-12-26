	.section .rodata
	.p2align 5
.LCthree:
	.double	3.0, 3.0, 3.0, 3.0

	.text
	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Defensive checks; the specified inputs always pass them. */
	testq	%rdi, %rdi
	jle	.Lreturn
	cmpq	$3, %rsi
	jl	.Lreturn

	movq	%rdx, %r12		/* Original A base. */
	movq	%rcx, %r13		/* Original B base. */
	movq	%rdi, %r14		/* Remaining time steps. */

	/* R15 = 8 * (n - 1), the offset of the last element. */
	leaq	-8(, %rsi, 8), %r15

	/* RBX = V = 32 * floor((n - 2) / 4). */
	leaq	-2(%rsi), %rax
	shrq	$2, %rax
	shlq	$5, %rax
	movq	%rax, %rbx

	vmovapd	.LCthree(%rip), %ymm3

.Ltime_step:
	/*
	 * First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
	 * RAX is the source cursor and RDX the destination cursor.
	 */
	leaq	8(%r12), %rax
	leaq	8(%r13), %rdx
	leaq	(%rax, %rbx), %rcx	/* Vector-loop limit. */

	cmpq	%rcx, %rax
	je	.Lab_scalar_setup

.Lab_vector:
	vmovupd	-8(%rax), %ymm0
	vmovupd	(%rax), %ymm1
	vmovupd	8(%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	cmpq	%rcx, %rax
	jne	.Lab_vector

.Lab_scalar_setup:
	leaq	(%r12, %r15), %r8	/* Address of A[n-1]. */
	cmpq	%r8, %rax
	je	.Lba_setup

.Lab_scalar:
	vmovsd	-8(%rax), %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	cmpq	%r8, %rax
	jne	.Lab_scalar

.Lba_setup:
	/*
	 * Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
	 */
	leaq	8(%r13), %rax
	leaq	8(%r12), %rdx
	leaq	(%rax, %rbx), %rcx	/* Vector-loop limit. */

	cmpq	%rcx, %rax
	je	.Lba_scalar_setup

.Lba_vector:
	vmovupd	-8(%rax), %ymm0
	vmovupd	(%rax), %ymm1
	vmovupd	8(%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	cmpq	%rcx, %rax
	jne	.Lba_vector

.Lba_scalar_setup:
	leaq	(%r13, %r15), %r8	/* Address of B[n-1]. */
	cmpq	%r8, %rax
	je	.Lstep_done

.Lba_scalar:
	vmovsd	-8(%rax), %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	cmpq	%r8, %rax
	jne	.Lba_scalar

.Lstep_done:
	decq	%r14
	jne	.Ltime_step

.Lreturn:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi1d, .-jacobi1d
	.section .note.GNU-stack,"",@progbits
