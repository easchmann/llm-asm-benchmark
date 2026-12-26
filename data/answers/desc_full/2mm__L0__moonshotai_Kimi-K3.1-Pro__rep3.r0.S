	.text
	.globl	mm2
	.type	mm2, @function
	.p2align	4
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	/* Stack arguments: B, C, and D. */
	movq	72(%rsp), %rbx
	movq	80(%rsp), %rbp
	movq	88(%rsp), %r10

	/* r12 = ni, r13 = nj, r14 = nk, r15 = nl. */
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	/* Preserve values needed to initialize the second stage. */
	movq	%rdi, 0(%rsp)		/* original ni */
	movq	%r8, 8(%rsp)		/* tmp base */

	movq	%r9, %rsi		/* current A row */
	movq	%r8, %rdi		/* current tmp row */
	leaq	0(, %r13, 8), %r8	/* nj * sizeof(double) */

	/*
	 * tmp[i,j] = sum_k (alpha * A[i,k]) * B[k,j].
	 * Four adjacent j values are accumulated in one YMM register.
	 */
.Ltmp_row_loop:
	movq	%rbx, %r9		/* B base for current j block */
	movq	%rdi, %rcx		/* tmp output address */
	movq	%r13, %r11		/* columns remaining */

.Ltmp_column_loop:
	cmpq	$4, %r11
	jb	.Ltmp_scalar_columns

	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%eax, %eax		/* k */
	movq	%r9, %rdx		/* &B[k,j] */

.Ltmp_vector_k_loop:
	vmovsd	(%rsi, %rax, 8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm2
	vmulpd	(%rdx), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4

	addq	%r8, %rdx
	incq	%rax
	cmpq	%r14, %rax
	jb	.Ltmp_vector_k_loop

	vmovupd	%ymm4, (%rcx)
	addq	$32, %r9
	addq	$32, %rcx
	subq	$4, %r11
	jmp	.Ltmp_column_loop

.Ltmp_scalar_columns:
	testq	%r11, %r11
	jz	.Ltmp_row_done

.Ltmp_scalar_column_loop:
	vxorpd	%xmm4, %xmm4, %xmm4
	xorl	%eax, %eax
	movq	%r9, %rdx

.Ltmp_scalar_k_loop:
	vmovsd	(%rsi, %rax, 8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	(%rdx), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4

	addq	%r8, %rdx
	incq	%rax
	cmpq	%r14, %rax
	jb	.Ltmp_scalar_k_loop

	vmovsd	%xmm4, (%rcx)
	addq	$8, %r9
	addq	$8, %rcx
	decq	%r11
	jnz	.Ltmp_scalar_column_loop

.Ltmp_row_done:
	leaq	(%rsi, %r14, 8), %rsi	/* next A row */
	leaq	(%rdi, %r13, 8), %rdi	/* next tmp row */
	decq	%r12
	jnz	.Ltmp_row_loop

	/*
	 * D[i,j] = beta * D[i,j] + sum_k tmp[i,k] * C[k,j].
	 */
	movq	0(%rsp), %r12		/* restore ni as row count */
	movq	8(%rsp), %rdi		/* current tmp row */
	leaq	0(, %r15, 8), %r14	/* nl * sizeof(double), C/D row stride */
	vbroadcastsd	%xmm1, %ymm6	/* beta */

.Ld_row_loop:
	movq	%rbp, %r9		/* C base for current j block */
	movq	%r10, %rsi		/* D output address */
	movq	%rdi, %rcx		/* current tmp row base */
	movq	%r15, %r11		/* columns remaining */

.Ld_column_loop:
	cmpq	$4, %r11
	jb	.Ld_scalar_columns

	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4
	xorl	%eax, %eax		/* k */
	movq	%r9, %rdx		/* &C[k,j] */

.Ld_vector_k_loop:
	vbroadcastsd	(%rcx, %rax, 8), %ymm2
	vmulpd	(%rdx), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4

	addq	%r14, %rdx
	incq	%rax
	cmpq	%r13, %rax
	jb	.Ld_vector_k_loop

	vmovupd	%ymm4, (%rsi)
	addq	$32, %r9
	addq	$32, %rsi
	subq	$4, %r11
	jmp	.Ld_column_loop

.Ld_scalar_columns:
	testq	%r11, %r11
	jz	.Ld_row_done

.Ld_scalar_column_loop:
	vmovsd	(%rsi), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	xorl	%eax, %eax
	movq	%r9, %rdx

.Ld_scalar_k_loop:
	vmovsd	(%rcx, %rax, 8), %xmm2
	vmulsd	(%rdx), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4

	addq	%r14, %rdx
	incq	%rax
	cmpq	%r13, %rax
	jb	.Ld_scalar_k_loop

	vmovsd	%xmm4, (%rsi)
	addq	$8, %r9
	addq	$8, %rsi
	decq	%r11
	jnz	.Ld_scalar_column_loop

.Ld_row_done:
	addq	%r8, %rdi		/* next tmp row */
	addq	%r14, %r10		/* next D row */
	decq	%r12
	jnz	.Ld_row_loop

	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
