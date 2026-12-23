	.section .rodata
	.p2align 3
.LC_eighth:
	.double 0.125
.LC_quarter:
	.double 0.25

	.text
	.p2align 4
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	/* Local slots hold the current source and destination arrays. */
	movq	%rdx, (%rsp)
	movq	%rcx, 8(%rsp)
	movq	%rdi, %r12		/* time steps remaining */

	/* r11 = row stride in bytes, r10 = plane stride in bytes. */
	movq	%rsi, %r11
	shlq	$3, %r11
	movq	%rsi, %r10
	imulq	%rsi, %r10
	shlq	$3, %r10

	vbroadcastsd	.LC_eighth(%rip), %ymm5
	vbroadcastsd	.LC_quarter(%rip), %ymm6

.Ltime_step:
	movl	$2, %r13d		/* A -> B, then B -> A */

.Lsweep:
	/* Start at (i,j,k) = (1,1,0); k is added by the inner loop. */
	movq	(%rsp), %rax
	addq	%r10, %rax
	addq	%r11, %rax
	movq	8(%rsp), %rbx
	addq	%r10, %rbx
	addq	%r11, %rbx

	leaq	-2(%rsi), %rdi		/* number of interior i planes */
.Li_loop:
	leaq	-2(%rsi), %r14		/* number of interior j rows */

.Lj_loop:
	/* Base addresses of the four neighboring rows. */
	movq	%rax, %rcx
	subq	%r10, %rcx		/* (i-1,j) */
	movq	%rax, %rdx
	addq	%r10, %rdx		/* (i+1,j) */
	movq	%rax, %rbp
	subq	%r11, %rbp		/* (i,j-1) */
	leaq	(%rax,%r11), %r8	/* (i,j+1) */

	movq	$1, %r9			/* k */

	/*
	 * The update can be written as
	 *   0.25 * center + 0.125 * (sum of the six neighbors).
	 * A vector is legal while its first k satisfies k <= n-5.
	 */
	leaq	-5(%rsi), %r15
	cmpq	%r9, %r15
	jl	.Lscalar_setup

	.p2align 4
.Lvector_loop:
	vmovupd	(%rax,%r9,8), %ymm0		/* center */
	vmovupd	(%rcx,%r9,8), %ymm1		/* i-1 */
	vmovupd	(%rdx,%r9,8), %ymm2		/* i+1 */
	vaddpd	%ymm2, %ymm1, %ymm1

	vmovupd	(%rbp,%r9,8), %ymm2		/* j-1 */
	vmovupd	(%r8,%r9,8), %ymm3		/* j+1 */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	vmovupd	-8(%rax,%r9,8), %ymm2		/* k-1 */
	vmovupd	8(%rax,%r9,8), %ymm3		/* k+1 */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	vmulpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%r9,8)

	addq	$4, %r9
	cmpq	%r9, %r15
	jge	.Lvector_loop

.Lscalar_setup:
	/* Scalar tail: interior k values satisfy k < n-1. */
	leaq	-1(%rsi), %r15
	cmpq	%r15, %r9
	jge	.Lrow_done

	.p2align 4
.Lscalar_loop:
	vmovsd	(%rax,%r9,8), %xmm0
	vmovsd	(%rcx,%r9,8), %xmm1
	vmovsd	(%rdx,%r9,8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	(%rbp,%r9,8), %xmm2
	vmovsd	(%r8,%r9,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	-8(%rax,%r9,8), %xmm2
	vmovsd	8(%rax,%r9,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmulsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%r9,8)

	incq	%r9
	cmpq	%r15, %r9
	jl	.Lscalar_loop

.Lrow_done:
	/* Advance to the next j row. */
	addq	%r11, %rax
	addq	%r11, %rbx
	decq	%r14
	jnz	.Lj_loop

	/* After the last j row, skip two rows to reach (i+1,1,0). */
	leaq	(%rax,%r11,2), %rax
	leaq	(%rbx,%r11,2), %rbx
	decq	%rdi
	jnz	.Li_loop

	/* Exchange source and destination for the next half-step. */
	movq	(%rsp), %r8
	movq	8(%rsp), %r9
	movq	%r9, (%rsp)
	movq	%r8, 8(%rsp)

	decq	%r13
	jnz	.Lsweep
	decq	%r12
	jnz	.Ltime_step

	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
