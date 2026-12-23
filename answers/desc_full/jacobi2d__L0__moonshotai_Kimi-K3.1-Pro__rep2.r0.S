	.text
	.p2align 4
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	movq	%rdi, %r12		/* remaining time steps */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* A */
	movq	%rcx, %r15		/* B */

	movq	%rsi, %rbx
	shlq	$3, %rbx		/* row stride in bytes */

	leaq	-1(%rsi), %rbp
	shlq	$3, %rbp		/* byte offset of column n-1 */

	vbroadcastsd	.LC0(%rip), %ymm1	/* 0.2 in every lane */

.Ltime_loop:
	/*
	 * First pass: B[i,j] = 0.2 * (A[i,j] + A[i,j-1] +
	 *                            A[i,j+1] + A[i+1,j] + A[i-1,j]).
	 *
	 * r8  = previous source row
	 * r9  = current source row
	 * r10 = next source row
	 * r11 = current destination row
	 */
	movq	%r14, %r8
	leaq	(%r8,%rbx), %r9
	leaq	(%r9,%rbx), %r10
	leaq	(%r15,%rbx), %r11

	movq	%r13, %rdx
	subq	$2, %rdx		/* n-2 interior rows */

.Lb_row_loop:
	movq	$8, %rax		/* byte offset of column 1 */

.Lb_vector_test:
	/* A vector store is possible when its end is still in the interior. */
	leaq	32(%rax), %rcx
	cmpq	%rbp, %rcx
	jg	.Lb_scalar_loop

	vmovupd	(%r9,%rax), %ymm0
	vaddpd	-8(%r9,%rax), %ymm0, %ymm0
	vaddpd	8(%r9,%rax), %ymm0, %ymm0
	vaddpd	(%r10,%rax), %ymm0, %ymm0
	vaddpd	(%r8,%rax), %ymm0, %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax)

	addq	$32, %rax
	jmp	.Lb_vector_test

.Lb_scalar_loop:
	cmpq	%rbp, %rax
	jge	.Lb_row_done

	vmovsd	(%r9,%rax), %xmm0
	vaddsd	-8(%r9,%rax), %xmm0, %xmm0
	vaddsd	8(%r9,%rax), %xmm0, %xmm0
	vaddsd	(%r10,%rax), %xmm0, %xmm0
	vaddsd	(%r8,%rax), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax)

	addq	$8, %rax
	jmp	.Lb_scalar_loop

.Lb_row_done:
	addq	%rbx, %r8
	addq	%rbx, %r9
	addq	%rbx, %r10
	addq	%rbx, %r11
	decq	%rdx
	jne	.Lb_row_loop

	/*
	 * Second pass: A[i,j] = 0.2 * (B[i,j] + B[i,j-1] +
	 *                             B[i,j+1] + B[i+1,j] + B[i-1,j]).
	 */
	movq	%r15, %r8
	leaq	(%r8,%rbx), %r9
	leaq	(%r9,%rbx), %r10
	leaq	(%r14,%rbx), %r11

	movq	%r13, %rdx
	subq	$2, %rdx

.La_row_loop:
	movq	$8, %rax

.La_vector_test:
	leaq	32(%rax), %rcx
	cmpq	%rbp, %rcx
	jg	.La_scalar_loop

	vmovupd	(%r9,%rax), %ymm0
	vaddpd	-8(%r9,%rax), %ymm0, %ymm0
	vaddpd	8(%r9,%rax), %ymm0, %ymm0
	vaddpd	(%r10,%rax), %ymm0, %ymm0
	vaddpd	(%r8,%rax), %ymm0, %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax)

	addq	$32, %rax
	jmp	.La_vector_test

.La_scalar_loop:
	cmpq	%rbp, %rax
	jge	.La_row_done

	vmovsd	(%r9,%rax), %xmm0
	vaddsd	-8(%r9,%rax), %xmm0, %xmm0
	vaddsd	8(%r9,%rax), %xmm0, %xmm0
	vaddsd	(%r10,%rax), %xmm0, %xmm0
	vaddsd	(%r8,%rax), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax)

	addq	$8, %rax
	jmp	.La_scalar_loop

.La_row_done:
	addq	%rbx, %r8
	addq	%rbx, %r9
	addq	%rbx, %r10
	addq	%rbx, %r11
	decq	%rdx
	jne	.La_row_loop

	decq	%r12
	jne	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.p2align 3
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
