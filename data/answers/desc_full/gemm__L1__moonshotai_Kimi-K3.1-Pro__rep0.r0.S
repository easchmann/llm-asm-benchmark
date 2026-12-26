	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx

	/* Keep broadcast copies of alpha and beta in vector registers. */
	vbroadcastsd	%xmm0, %ymm2
	vbroadcastsd	%xmm1, %ymm3

	testq	%rdi, %rdi
	je	.Ldone

	/*
	 * rdi = remaining rows
	 * rsi = nj
	 * rdx = nk
	 * rcx = current C row
	 * r8  = current A element
	 * r9  = base of B
	 */
.Lrow_loop:
	/* Scale the current row of C by beta. */
	movq	%rcx, %rax
	movq	%rsi, %rbx

	cmpq	$4, %rbx
	jb	.Lscale_tail_test

	.p2align 4
.Lscale_vector:
	vmulpd	(%rax), %ymm3, %ymm4
	vmovupd	%ymm4, (%rax)
	addq	$32, %rax
	subq	$4, %rbx
	cmpq	$4, %rbx
	jae	.Lscale_vector

.Lscale_tail_test:
	testq	%rbx, %rbx
	je	.Lrow_scaled

.Lscale_scalar:
	vmulsd	(%rax), %xmm3, %xmm4
	vmovsd	%xmm4, (%rax)
	addq	$8, %rax
	decq	%rbx
	jne	.Lscale_scalar

.Lrow_scaled:
	testq	%rdx, %rdx
	je	.Lnext_row

	movq	%rdx, %r11		/* remaining k values */
	movq	%r9, %r10		/* current B element */

	.p2align 4
.Lk_loop:
	/* ymm5/xmm5 = alpha * A[i][k], broadcast to all lanes. */
	vbroadcastsd	(%r8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5

	movq	%rcx, %rax		/* current C element */
	movq	%rsi, %rbx		/* remaining columns */

	cmpq	$4, %rbx
	jb	.Lupdate_tail_test

	.p2align 4
.Lupdate_vector:
	vmovupd	(%r10), %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	(%rax), %ymm6, %ymm6
	vmovupd	%ymm6, (%rax)

	addq	$32, %r10
	addq	$32, %rax
	subq	$4, %rbx
	cmpq	$4, %rbx
	jae	.Lupdate_vector

.Lupdate_tail_test:
	testq	%rbx, %rbx
	je	.Lk_done

.Lupdate_scalar:
	vmovsd	(%r10), %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	(%rax), %xmm6, %xmm6
	vmovsd	%xmm6, (%rax)

	addq	$8, %r10
	addq	$8, %rax
	decq	%rbx
	jne	.Lupdate_scalar

.Lk_done:
	/* r10 already points to the next row of B. */
	addq	$8, %r8
	decq	%r11
	jne	.Lk_loop

.Lnext_row:
	leaq	(, %rsi, 8), %rax
	addq	%rax, %rcx
	decq	%rdi
	jne	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
