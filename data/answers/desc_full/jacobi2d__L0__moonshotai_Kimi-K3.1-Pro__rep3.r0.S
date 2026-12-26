	.section	.rodata
	.align 8
.Lpoint_two:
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

	movq	%rdi, %r14		/* remaining time steps */
	movq	%rdx, %r12		/* A */
	movq	%rcx, %r13		/* B */

	leaq	-2(%rsi), %rbp		/* interior rows/columns: n - 2 */
	movq	%rsi, %r15
	shlq	$3, %r15		/* row stride in bytes */
	movq	%r15, %rbx
	negq	%rbx			/* negative row stride */

	vbroadcastsd	.Lpoint_two(%rip), %ymm7

.Ltime_loop:
	/* First pass: B = stencil(A). */
	movq	%rbp, %r11		/* interior rows remaining */
	leaq	8(%r12,%r15), %rax	/* &A[1*n + 1] */
	leaq	8(%r13,%r15), %rdx	/* &B[1*n + 1] */

.Lb_row:
	movq	%rbp, %r10		/* interior columns remaining */
	cmpq	$4, %r10
	jb	.Lb_scalar_test

.Lb_vector_loop:
	vmovupd	(%rax), %ymm0		/* center */
	vaddpd	-8(%rax), %ymm0, %ymm0	/* left */
	vaddpd	8(%rax), %ymm0, %ymm0	/* right */
	vaddpd	(%rax,%r15), %ymm0, %ymm0	/* row i + 1 */
	vaddpd	(%rax,%rbx), %ymm0, %ymm0	/* row i - 1 */
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.Lb_vector_loop

.Lb_scalar_test:
	testq	%r10, %r10
	jz	.Lb_row_done

.Lb_scalar_loop:
	vmovsd	(%rax), %xmm0
	vaddsd	-8(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	(%rax,%r15), %xmm0, %xmm0
	vaddsd	(%rax,%rbx), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	decq	%r10
	jnz	.Lb_scalar_loop

.Lb_row_done:
	/* After n-2 elements, adding 16 advances to (i+1, 1). */
	addq	$16, %rax
	addq	$16, %rdx
	decq	%r11
	jnz	.Lb_row

	/* Second pass: A = stencil(B). */
	movq	%rbp, %r11
	leaq	8(%r13,%r15), %rax	/* &B[1*n + 1] */
	leaq	8(%r12,%r15), %rdx	/* &A[1*n + 1] */

.La_row:
	movq	%rbp, %r10
	cmpq	$4, %r10
	jb	.La_scalar_test

.La_vector_loop:
	vmovupd	(%rax), %ymm0
	vaddpd	-8(%rax), %ymm0, %ymm0
	vaddpd	8(%rax), %ymm0, %ymm0
	vaddpd	(%rax,%r15), %ymm0, %ymm0
	vaddpd	(%rax,%rbx), %ymm0, %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.La_vector_loop

.La_scalar_test:
	testq	%r10, %r10
	jz	.La_row_done

.La_scalar_loop:
	vmovsd	(%rax), %xmm0
	vaddsd	-8(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	(%rax,%r15), %xmm0, %xmm0
	vaddsd	(%rax,%rbx), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	decq	%r10
	jnz	.La_scalar_loop

.La_row_done:
	addq	$16, %rax
	addq	$16, %rdx
	decq	%r11
	jnz	.La_row

	decq	%r14
	jnz	.Ltime_loop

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
