	.section	.rodata
	.p2align	3
.LC0:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Defensive handling of empty iteration spaces. */
	testq	%rdi, %rdi
	jle	.Lreturn
	cmpq	$3, %rsi
	jl	.Lreturn

	movq	%rdi, %r14		/* remaining time steps */
	movq	%rdx, %r12		/* A */
	movq	%rcx, %r13		/* B */
	leaq	-2(%rsi), %r15		/* m = n - 2 */
	leaq	(,%rsi,8), %rbp		/* S = 8*n */
	movq	%rbp, %rbx
	negq	%rbx			/* -S */
	leaq	(,%r15,8), %rax		/* T = 8*m */

	movq	%r15, %rdi
	shrq	$2, %rdi
	shlq	$5, %rdi		/* V = 32*floor(m/4) */

	vbroadcastsd	.LC0(%rip), %ymm1

.Ltime_loop:
	/* First sweep: A -> B. */
	movq	%r12, %r8
	movq	%r13, %r9
	leaq	8(%r12,%rbp), %r10	/* &A[1*n + 1] */
	leaq	8(%r13,%rbp), %r11	/* &B[1*n + 1] */
	movq	%r15, %rsi		/* interior-row count */

.Lrow_loop:
	xorl	%edx, %edx		/* x = 8*(j-1) */

.Lvector_test:
	cmpq	%rdi, %rdx
	jae	.Lscalar_test

	leaq	(%r10,%rdx), %rcx	/* source center address */

	vmovupd	(%rcx), %ymm0		/* center */
	vmovupd	-8(%rcx), %ymm2		/* west */
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	8(%rcx), %ymm2		/* east */
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%rcx,%rbp), %ymm2	/* south */
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%rcx,%rbx), %ymm2	/* north */
	vaddpd	%ymm2, %ymm0, %ymm0

	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rdx)

	addq	$32, %rdx
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%rax, %rdx
	jae	.Lrow_done

	leaq	(%r10,%rdx), %rcx

	vmovsd	(%rcx), %xmm0		/* center */
	vmovsd	-8(%rcx), %xmm2		/* west */
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	8(%rcx), %xmm2		/* east */
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rcx,%rbp), %xmm2	/* south */
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rcx,%rbx), %xmm2	/* north */
	vaddsd	%xmm2, %xmm0, %xmm0

	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rdx)

	addq	$8, %rdx
	jmp	.Lscalar_test

.Lrow_done:
	addq	%rbp, %r10
	addq	%rbp, %r11
	decq	%rsi
	jne	.Lrow_loop

	/* If the first sweep just finished, perform the second: B -> A. */
	cmpq	%r12, %r8
	jne	.Ltime_done

	movq	%r13, %r8
	movq	%r12, %r9
	leaq	8(%r13,%rbp), %r10	/* &B[1*n + 1] */
	leaq	8(%r12,%rbp), %r11	/* &A[1*n + 1] */
	movq	%r15, %rsi
	jmp	.Lrow_loop

.Ltime_done:
	decq	%r14
	jne	.Ltime_loop

.Lreturn:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
